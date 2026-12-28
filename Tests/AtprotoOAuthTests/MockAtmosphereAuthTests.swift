//
//  MockAtmosphereAuthTests.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import OAuth4Swift
import Testing

@testable import AtprotoOAuthMocks

/// A DPoP proof without an `Authorization` header is unauthenticated only where
/// that is legitimate: PAR and token requests to an authorization server, sent
/// before there is an access token. Anywhere else it means the client dropped its
/// access token, and MockAtmosphere must fail the request so tests catch it.
struct MockAtmosphereAuthTests {
	enum PDSKind: CaseIterable {
		/// the PDS is its own authorization server
		case standalone
		/// the PDS sits behind an entryway, as bsky.social's do
		case behindEntryway
	}

	@Test(arguments: PDSKind.allCases)
	func dpopProofWithoutAuthorizationIsRejectedByPDS(_ kind: PDSKind) async throws {
		let atmosphere = MockAtmosphere()
		let handle = try Atproto.Handle(string: "alice.example.com")
		let did =
			switch kind {
			case .standalone:
				try await atmosphere.createDid(handle: handle)
			case .behindEntryway:
				try await atmosphere.createEntryway().createDid(handle: handle)
			}
		let pdsUrl = try #require(await atmosphere.resolve(did: did)).pdsUrl

		var components = try #require(
			URLComponents(
				url: pdsUrl.appending(path: "xrpc/com.atproto.repo.getRecord"),
				resolvingAgainstBaseURL: false
			))
		components.queryItems = [
			.init(name: "repo", value: did.rawValue),
			.init(name: "collection", value: "app.bsky.actor.profile"),
			.init(name: "rkey", value: "self"),
		]
		let request = try BundledHTTPRequest(
			url: try #require(components.url),
			headerFields: [try #require(.dpop): "mock-dpop"]
		)

		await #expect(throws: MockAtmosphere.Errors.authHeaderMismatch) {
			try await atmosphere.data(for: request)
		}
	}

	@Test func dpopProofWithoutAuthorizationIsAcceptedByEntryway() async throws {
		let atmosphere = MockAtmosphere()
		let entryway = try await atmosphere.createEntryway()
		_ = try await entryway.createDid(
			handle: try Atproto.Handle(string: "alice.example.com")
		)

		let parUrl = entryway.authorizationServer.url(for: .pushedAuthorizationRequest)
		await entryway.authorizationServer.fetcher
			.on(parUrl, method: .post)
			.enqueue(
				.success(
					.status(
						.created,
						data:
							#"{"request_uri":"urn:ietf:params:oauth:request_uri:test","expires_in":60}"#
							.utf8Data
					)))

		let request = try BundledHTTPRequest(
			method: .post,
			url: parUrl,
			headerFields: [try #require(.dpop): "mock-dpop"],
			body: Data()
		)

		let response = try await atmosphere.data(for: request)
		#expect(response.response.status == .created)
	}
}
