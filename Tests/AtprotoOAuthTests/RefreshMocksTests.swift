//
//  RefreshMocksTests.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoClientMocks
import AtprotoOAuth
import AtprotoOAuthMocks
import AtprotoTypes
import Foundation
import OAuth4Swift
import Testing

/// Drives a refresh the way another package's tests do. The plain imports are
/// the point: `@testable` here would hide a helper that isn't public.
struct RefreshMocksTests {
	let atmosphere = MockAtmosphere()

	@Test func acceptedRefreshSavesTheGivenTokens() async throws {
		let (did, server) = try await makeAccount()
		let (agent, saveStream) = try await restoreSession(did: did, issuer: server)
		try await server.acceptRefresh(
			for: did,
			accessToken: "new-access",
			refreshToken: "new-refresh",
			scopes: ["atproto", "transition:generic"]
		)

		let token = try await agent.refresh()?.value

		#expect(try token?.value.utf8String() == "new-access")
		var saves = saveStream.makeAsyncIterator()
		let lastSave = try #require(await saves.next())
		let saved = try #require(lastSave)
		#expect(try saved.accessToken.value.utf8String() == "new-access")
		#expect(try saved.refreshToken?.value.utf8String() == "new-refresh")
		#expect(saved.scopes == ["atproto", "transition:generic"])
	}

	@Test func rejectedRefreshEndsTheSession() async throws {
		let (did, server) = try await makeAccount()
		let (agent, saveStream) = try await restoreSession(did: did, issuer: server)
		await server.rejectRefresh()

		await #expect(throws: OAuthSessionError.sessionInactive) {
			try await agent.refresh()?.value
		}

		var saves = saveStream.makeAsyncIterator()
		let lastSave = try #require(await saves.next())
		#expect(lastSave == nil)
		var updates = agent.updateStream.makeAsyncIterator()
		#expect(await updates.next() == .loggedOut)
	}

	@Test func debounceSkipsARecentRefresh() async throws {
		let (did, server) = try await makeAccount()
		let (agent, _) = try await restoreSession(did: did, issuer: server)
		try await server.acceptRefresh(
			for: did, accessToken: "new-access", refreshToken: "new-refresh")

		//the session's refresh token was issued just now
		#expect(try await agent.refresh(debounce: 3600) == nil)
		#expect(try await agent.refresh(debounce: 0) != nil)
	}

	@Test func agentSendsAuthenticatedRequests() async throws {
		let (did, server) = try await makeAccount()
		let (agent, _) = try await restoreSession(
			did: did,
			issuer: server,
			accessToken: try await atmosphere.salted(did: did)
		)

		#expect(agent.did == did)
		#expect(agent.authenticatedDID == did)
		//the mock serves reads to anyone, but a write only to the signed-in account
		let subject = Atproto.DID.mock()
		_ = try await agent.createRecord(
			Lexicon.App.Bsky.Graph.Block(subject: subject, createdAt: .now))
	}

	/// oauth4swift's protocols are public, so a conformance would put the refresh
	/// token and the session's internals in reach of every client.
	@Test func agentConformsToNoOAuthProtocol() async throws {
		let (did, server) = try await makeAccount()
		let agent: Any = try await restoreSession(did: did, issuer: server).0

		#expect(agent is any Atproto.AuthPDSAgent)
		#expect(!(agent is any OAuth.SessionCapabilities))
		#expect(!(agent is any OAuth.DPoP.Signing))
		#expect(!(agent is any OAuth.ClientAuth.Authenticable))
	}
}

extension RefreshMocksTests {
	private func makeAccount() async throws -> (Atproto.DID, MockAS) {
		let did = try await atmosphere.createDid(
			handle: try Atproto.Handle(string: "alice.example.com"))
		return (did, try #require(await atmosphere.authorizationServer(for: did)))
	}

	private func restoreSession(
		did: Atproto.DID,
		issuer: MockAS,
		accessToken: String = "original-access"
	) async throws -> (AtprotoOAuthAgent, AsyncStream<OAuth.SessionState.TokenState?>) {
		let session = OAuth.SessionState.Archive(
			clientId: "https://client.example.com",
			dPopKey: .generateP256(),
			issuingServer: issuer.issuerUrl.absoluteString,
			grantScopes: ["atproto"],
			tokenState: try .mock(
				accessToken: try .mock(value: accessToken),
				refreshToken: try .mock(value: "original-refresh"))
		)
		return try await atmosphere.mockClient
			.restore(archive: .init(did: did.rawValue, session: session))
	}
}
