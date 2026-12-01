//
//  AuthorizationCallbackStateTests.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoClientMocks
import AtprotoOAuth
import AtprotoOAuthMocks
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import GermConvenienceMocks
import OAuth4Swift
import Testing

///The callback must carry the `state` sent in the pushed authorization request,
///so a redirect that wasn't issued for this authorization is refused before any
///authorization code is exchanged.
struct AuthorizationCallbackStateTests {
	@Test func callbackWithMismatchedStateIsRejected() async throws {
		let (error, tokenRequests) = try await Self.authorize { _ in "another-state" }

		guard case .stateTokenMismatch? = error as? OAuth.Errors else {
			Issue.record(
				"expected stateTokenMismatch, got \(String(describing: error))")
			return
		}
		#expect(tokenRequests.isEmpty)
	}

	@Test func callbackWithMissingStateIsRejected() async throws {
		let (error, tokenRequests) = try await Self.authorize { _ in nil }

		guard case .stateTokenMismatch? = error as? OAuth.Errors else {
			Issue.record(
				"expected stateTokenMismatch, got \(String(describing: error))")
			return
		}
		#expect(tokenRequests.isEmpty)
	}

	///Control for the two rejections: a callback echoing the pushed `state` gets
	///past the state check to the token request, so the harness builds a callback
	///the client would otherwise accept.
	@Test func callbackWithMatchingStateReachesTokenRequest() async throws {
		let (error, tokenRequests) = try await Self.authorize { $0 }

		if case .stateTokenMismatch? = error as? OAuth.Errors {
			Issue.record("callback echoing the pushed state was refused")
		}
		#expect(!tokenRequests.isEmpty)
	}

	///Runs `authorize()` against a mock PDS that is its own authorization
	///server, answering the redirect with a callback whose `state` is
	///`callbackState(pushedState)`, and returns the error `authorize()` threw and
	///the requests that reached the token endpoint.
	private static func authorize(
		callbackState: @escaping @Sendable (String) -> String?
	) async throws -> (Error?, [BundledHTTPRequest]) {
		let atmosphere = MockAtmosphere()
		let did = try await atmosphere.createDid(
			handle: try Atproto.Handle(string: "alice.example.com")
		)
		let authorizationServer = try #require(
			await atmosphere.authorizationServer(for: did)
		)

		let parUrl = authorizationServer.url(for: .pushedAuthorizationRequest)
		await authorizationServer.fetcher
			.on(parUrl, method: .post)
			.enqueue(
				.success(
					.status(
						.created,
						data:
							#"{"request_uri":"urn:ietf:params:oauth:request_uri:test","expires_in":60}"#
							.utf8Data
					)))

		let issuer = authorizationServer.issuerUrl.absoluteString
		let client = try await atmosphere.mockClient { _, _ in
			let parRequest = try await authorizationServer.fetcher
				.firstRequest(for: parUrl, method: .post)
			let pushedState = try FormParameters(parsing: try #require(parRequest.body))
				.get(name: "state").unwrapped
			var callback = "com.example.static:/oauth?code=test-code&iss=\(issuer)"
			if let state = callbackState(pushedState) {
				callback += "&state=\(state)"
			}
			return try URL(string: callback).unwrapped
		}

		var thrown: Error?
		do {
			_ = try await client.authorize(identity: .did(did))
		} catch {
			thrown = error
		}
		let tokenRequests = await authorizationServer.fetcher
			.requests(for: authorizationServer.url(for: .token))
		return (thrown, tokenRequests)
	}
}
