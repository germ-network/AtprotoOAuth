//
//  RefreshIssuerTests.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoClientMocks
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import GermConvenienceMocks
import OAuth4Swift
import Testing

@testable import AtprotoOAuth
@testable import AtprotoOAuthMocks

///A refresh token is only valid with the authorization server that issued it.
///If the account's DID document directs to a new one, we don't send
///a token from a different server.
///
///The user will have to sign in again.
struct RefreshIssuerTests {
	let atmosphere = MockAtmosphere()

	@Test func movedAccountDoesNotSendRefreshTokenToNewIssuer() async throws {
		let (did, issuer) = try await makeAccount("alice.example.com")
		let (otherDid, newIssuer) = try await makeAccount("bob.example.com")
		let (agent, saveStream) = try await restoreSession(did: did, issuer: issuer)
		await acceptRefresh(at: newIssuer, for: did)

		try await atmosphere.move(did, toPDSOf: otherDid)

		await #expect(throws: OAuthSessionError.sessionInactive) {
			try await agent.refresh()?.value
		}
		#expect(await tokenRequests(at: newIssuer).isEmpty)
		#expect(await tokenRequests(at: issuer).isEmpty)
		try await expectEnded(agent, saveStream)
	}

	///If the account moves after a refresh, the next refresh should end the session.
	///Guards against caching the server metadata across a refresh.
	@Test func moveAfterAnEarlierRefreshEndsSession() async throws {
		let (did, issuer) = try await makeAccount("alice.example.com")
		let (otherDid, newIssuer) = try await makeAccount("bob.example.com")
		let (agent, saveStream) = try await restoreSession(did: did, issuer: issuer)
		await acceptRefresh(at: issuer, for: did)
		await acceptRefresh(at: newIssuer, for: did)
		_ = try await agent.refresh()?.value

		try await atmosphere.move(did, toPDSOf: otherDid)

		await #expect(throws: OAuthSessionError.sessionInactive) {
			try await agent.refresh()?.value
		}
		#expect(await tokenRequests(at: newIssuer).isEmpty)
		#expect(await tokenRequests(at: issuer).count == 1)
		try await expectEnded(agent, saveStream)
	}

	///Moving between PDSes behind one entryway keeps the issuer, and the session.
	@Test func moveBehindTheSameIssuerKeepsSession() async throws {
		let entryway = try await atmosphere.createEntryway()
		let did = try await entryway.createDid(
			handle: try Atproto.Handle(string: "alice.example.com"))
		let otherDid = try await entryway.createDid(
			handle: try Atproto.Handle(string: "bob.example.com"))
		let issuer = entryway.authorizationServer
		let (agent, _) = try await restoreSession(did: did, issuer: issuer)
		await acceptRefresh(at: issuer, for: did)

		try await atmosphere.move(did, toPDSOf: otherDid)

		let token = try await agent.refresh()?.value
		#expect(try token?.value.utf8String() == "refreshed-access")
		#expect(await tokenRequests(at: issuer).count == 1)
	}

	///Not knowing the current issuer is not a mismatch: an offline client keeps
	///its session and can refresh later.
	@Test func unresolvableAccountKeepsSession() async throws {
		let (did, issuer) = try await makeAccount("alice.example.com")
		let (agent, _) = try await restoreSession(did: did, issuer: issuer)

		await atmosphere.setDidDoc(nil, for: did)

		let token = try await agent.refresh()?.value
		#expect(try token?.value.utf8String() == "original-access")
		#expect(await tokenRequests(at: issuer).isEmpty)
	}

	///A server that can't be read is not a mismatch either.
	@Test func failedDiscoveryKeepsSession() async throws {
		let (did, issuer) = try await makeAccount("alice.example.com")
		let (agent, _) = try await restoreSession(did: did, issuer: issuer)
		await issuer.fetcher
			.on(issuer.url(for: .metadata), method: .get)
			.always(.success(.status(.serviceUnavailable)))

		let token = try await agent.refresh()?.value
		#expect(try token?.value.utf8String() == "original-access")
		#expect(await tokenRequests(at: issuer).isEmpty)
		#expect(try await agent.authToken.value.utf8String() == "original-access")
	}
}

extension RefreshIssuerTests {
	private func makeAccount(_ handle: String) async throws -> (Atproto.DID, MockAS) {
		let did = try await atmosphere.createDid(
			handle: try Atproto.Handle(string: handle))
		return (did, try #require(await atmosphere.authorizationServer(for: did)))
	}

	private func restoreSession(
		did: Atproto.DID,
		issuer: MockAS
	) async throws -> (AtprotoOAuthAgent, AsyncStream<OAuth.SessionState.TokenState?>) {
		let session = OAuth.SessionState.Archive(
			clientId: "https://client.example.com",
			dPopKey: .generateP256(),
			issuingServer: issuer.issuerUrl.absoluteString,
			grantScopes: ["atproto"],
			tokenState: try .mock(
				accessToken: try .mock(value: "original-access"),
				refreshToken: try .mock(value: "original-refresh")
			)
		)
		return try await atmosphere.mockClient
			.restore(archive: .init(did: did.rawValue, session: session))
	}

	private func acceptRefresh(at server: MockAS, for did: Atproto.DID) async {
		let body = """
			{"access_token":"refreshed-access","refresh_token":"refreshed-refresh",\
			"token_type":"DPoP","expires_in":300,"scope":"atproto","sub":"\(did.rawValue)"}
			"""
		await server.fetcher
			.on(server.url(for: .token), method: .post)
			.always(.success(.ok(body)))
	}

	private func tokenRequests(at server: MockAS) async -> [BundledHTTPRequest] {
		await server.fetcher.requests(for: server.url(for: .token))
	}

	private func expectEnded(
		_ agent: AtprotoOAuthAgent,
		_ saveStream: AsyncStream<OAuth.SessionState.TokenState?>
	) async throws {
		//the stream buffers only the newest save, so this is the last one
		var saves = saveStream.makeAsyncIterator()
		let lastSave = try #require(await saves.next())
		if lastSave != nil {
			Issue.record("the saved session must be cleared")
		}
		var updates = agent.updateStream.makeAsyncIterator()
		#expect(await updates.next() == .loggedOut)
		await #expect(throws: OAuthSessionError.sessionInactive) {
			try await agent.authToken
		}
		await #expect(throws: OAuthSessionError.sessionInactive) {
			try await agent.session.authServerMetadata
		}
	}
}

extension MockAtmosphere {
	fileprivate func move(_ did: Atproto.DID, toPDSOf host: Atproto.DID) throws {
		let pdsUrl = try didDocs[host].unwrapped.pdsUrl
		didDocs[did] = .init(
			context: [],
			id: did.rawValue,
			alsoKnownAs: [],
			verificationMethod: [],
			service: [
				.init(
					id: "#atproto_pds",
					type: "AtprotoPersonalDataServer",
					serviceEndpoint: pdsUrl
				)
			]
		)
	}

	fileprivate func setDidDoc(_ didDoc: Atproto.DIDDocument?, for did: Atproto.DID) {
		didDocs[did] = didDoc
	}
}
