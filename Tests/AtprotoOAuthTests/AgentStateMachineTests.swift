//
//  AgentStateMachineTests.swift
//  AtprotoOAuth
//
//  Exercises AtprotoOAuthSession.startRefresh state transitions without
//  hitting the network. Refresh paths do not invoke the resolver, so a
//  stub conformance is enough.
//

import AtprotoClient
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import GermConvenienceURLSession
import OAuth4Swift
import Testing

@testable import AtprotoOAuth

#if canImport(FoundationNetworking)
	import FoundationNetworking
#endif

@Suite("AtprotoOAuthAgent state machine")
struct AgentStateMachineTests {
	static let clientId = "https://test.example.com/client.json"
	static let testDID = "did:plc:4yvwfwxfz5sney4twepuzdu7"

	let agent: AtprotoOAuthAgent
	let saveStream: AsyncStream<OAuth.SessionState.TokenState?>
	let originalAccessToken: OAuth.AccessToken

	let resolver: Atproto.Resolver = StubResolver()

	init() throws {
		var archive = try OAuth.SessionState.Archive.mock()
		originalAccessToken = archive.tokenState.accessToken

		archive.tokenState.refreshToken = try .mock(
			value: "refresh-\(UUID().uuidString)"
		)

		(agent, saveStream) = try AtprotoOAuthAgent.restore(
			archive: .init(did: Self.testDID, session: archive),
			clientId: Self.clientId,
			authFetcher: URLSession.manualRedirect(),
			atprotoResolver: resolver
		)
	}

	@Test("startRefresh coalesces concurrent calls into a single Task")
	func coalesce() async throws {
		let (gate, gateContinuation) =
			AsyncStream<OAuth.SessionState.TokenState?>.makeStream()

		let task1 = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in
				var iter = gate.makeAsyncIterator()
				return await iter.next() ?? nil
			}
		)
		let task2 = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in
				Issue.record(
					"Second refreshClosure should not run while a refresh is in flight"
				)
				return nil
			}
		)
		let first = try #require(task1)
		let second = try #require(task2)
		#expect(first == second)

		gateContinuation.yield(try .mock())
		gateContinuation.finish()
		_ = try? await first.value
	}

	@Test("continueCondition returning false skips refresh and leaves state active")
	func skipsWhenConditionFalse() async throws {
		let result = await agent.session.startRefresh(
			continueCondition: { _ in false },
			refreshClosure: { _, _ in
				Issue.record(
					"refreshClosure must not run when continueCondition is false"
				)
				return nil
			}
		)
		#expect(result == nil)
		let token = try await agent.authToken
		#expect(token == originalAccessToken)
	}

	@Test("refreshClosure returning nil transitions to expired and emits loggedOut")
	func nilResultExpiresSession() async throws {

		// Subscribe before triggering so we don't race the buffering policy
		// (bufferingNewest(1) keeps only the most recent event).
		var saveIter = saveStream.makeAsyncIterator()
		var updateIter = agent.updateStream.makeAsyncIterator()

		let task = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in nil }
		)
		let unwrapped = try #require(task)
		await #expect(throws: OAuthSessionError.sessionInactive) {
			_ = try await unwrapped.value
		}

		switch await saveIter.next() {
		case .some(.none):
			break  // expected: stream yielded a nil TokenState on teardown
		case .some(.some):
			Issue.record(
				"saveStream yielded a non-nil TokenState; expected nil on expiry"
			)
		case .none:
			Issue.record("saveStream ended without yielding")
		}

		switch await updateIter.next() {
		case .loggedOut:
			break
		case .none:
			Issue.record("updateStream ended without yielding")
		}

		await #expect(throws: OAuthSessionError.sessionInactive) {
			_ = try await agent.authToken
		}
	}

	@Test("refreshClosure throwing reverts to active and surfaces previous access token")
	func throwRevertsToActive() async throws {
		struct Boom: Error {}

		let task = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in throw Boom() }
		)
		let unwrapped = try #require(task)
		let returned = try await unwrapped.value
		#expect(returned == originalAccessToken)

		let token = try await agent.authToken
		#expect(token == originalAccessToken)
	}

	@Test("active state without a refresh token returns nil from startRefresh")
	func noRefreshTokenReturnsNil() async throws {
		//		let (agent, _, _) = try makeAgent(includeRefreshToken: false)
		try await agent.session.clearRefresh()
		let result = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in
				Issue.record(
					"refreshClosure must not run without a refresh token"
				)
				return nil
			}
		)
		#expect(result == nil)
	}

	@Test("successful refresh installs the new access token and stays active")
	func successUpdatesAccessToken() async throws {
		var saveIter = saveStream.makeAsyncIterator()

		let newAccessTokenValue = "access-\(UUID().uuidString)"
		let newTokenState = try OAuth.SessionState.TokenState.mock(
			accessToken: try .mock(value: newAccessTokenValue),
			refreshToken: try .mock(value: "refresh-\(UUID().uuidString)")
		)

		let task = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in newTokenState }
		)
		let unwrapped = try #require(task)
		let returned = try await unwrapped.value
		#expect(try returned.value.utf8String() == newAccessTokenValue)
		#expect(returned != originalAccessToken)

		switch await saveIter.next() {
		case .some(.some(let saved)):
			#expect(
				try saved.accessToken.value.utf8String()
					== newAccessTokenValue)
		case .some(.none):
			Issue.record("saveStream yielded nil; expected the new TokenState")
		case .none:
			Issue.record("saveStream ended without yielding")
		}

		let token = try await agent.authToken
		#expect(try token.value.utf8String() == newAccessTokenValue)
	}

	@Test("refreshNotSupported with a valid access token preserves the session")
	func refreshNotSupportedPreservesValidToken() async throws {
		let validToken = try OAuth.AccessToken.mock(expiresIn: 3600)
		let (agent, _) = try Self.makeAgent(accessToken: validToken)

		let task = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in
				throw OAuth.Errors.refreshNotSupported
			}
		)
		let unwrapped = try #require(task)
		let returned = try await unwrapped.value
		#expect(returned == validToken)

		let token = try await agent.authToken
		#expect(token == validToken)
	}

	@Test("refreshNotSupported with an expired access token terminates the session")
	func refreshNotSupportedExpiredTokenTerminates() async throws {
		let (agent, saveStream) = try Self.makeAgent(
			accessToken: .mock(expiresIn: -60)
		)
		var saveIter = saveStream.makeAsyncIterator()
		var updateIter = agent.updateStream.makeAsyncIterator()

		let task = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in
				throw OAuth.Errors.refreshNotSupported
			}
		)
		let unwrapped = try #require(task)
		await #expect(throws: OAuthSessionError.sessionInactive) {
			_ = try await unwrapped.value
		}

		switch await saveIter.next() {
		case .some(.none):
			break  // expected: stream yielded a nil TokenState on teardown
		case .some(.some):
			Issue.record(
				"saveStream yielded a non-nil TokenState; expected nil on expiry"
			)
		case .none:
			Issue.record("saveStream ended without yielding")
		}

		switch await updateIter.next() {
		case .loggedOut:
			break
		case .none:
			Issue.record("updateStream ended without yielding")
		}

		await #expect(throws: OAuthSessionError.sessionInactive) {
			_ = try await agent.authToken
		}
	}

	static func makeAgent(
		accessToken: OAuth.AccessToken
	) throws -> (
		AtprotoOAuthAgent,
		AsyncStream<OAuth.SessionState.TokenState?>
	) {
		var archive = try OAuth.SessionState.Archive.mock()
		archive.tokenState.accessToken = accessToken
		archive.tokenState.refreshToken = try .mock(
			value: "refresh-\(UUID().uuidString)"
		)
		return try AtprotoOAuthAgent.restore(
			archive: .init(did: testDID, session: archive),
			clientId: clientId,
			authFetcher: URLSession.manualRedirect(),
			atprotoResolver: StubResolver()
		)
	}

	@Test("startRefresh on an expired session returns nil")
	func expiredStateReturnsNil() async throws {

		// First refresh returns nil → transitions agent into .expired.
		let expireTask = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in nil }
		)
		let unwrappedExpire = try #require(expireTask)
		await #expect(throws: OAuthSessionError.sessionInactive) {
			_ = try await unwrappedExpire.value
		}

		// A subsequent startRefresh hits the .expired branch and returns nil
		// without invoking the closure.
		let result = await agent.session.startRefresh(
			continueCondition: { _ in true },
			refreshClosure: { _, _ in
				Issue.record(
					"refreshClosure must not run once the session is expired"
				)
				return nil
			}
		)
		#expect(result == nil)
	}

	enum Errors: LocalizedError {
		case forceThrow
		case incorrectState
	}
}

extension AtprotoOAuthSession {
	func clearRefresh() throws {
		guard case .active(let sessionState) = state else {
			throw AgentStateMachineTests.Errors.incorrectState
		}
		sessionState.tokenState.refreshToken = nil
		state = .active(sessionState)
	}
}

private struct StubResolver: Atproto.Resolver {
	func resolve(handle: Atproto.Handle) async throws -> Atproto.DID? { nil }
	func resolve(did: Atproto.DID) async throws -> Atproto.DIDDocument? { nil }
}
