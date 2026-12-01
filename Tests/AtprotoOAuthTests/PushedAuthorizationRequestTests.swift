//
//  PushedAuthorizationRequestTests.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoOAuth
import AtprotoOAuthMocks
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import GermConvenienceMocks
import OAuth4Swift
import Testing

struct PushedAuthorizationRequestTests {
	static let handle = try! Atproto.Handle(string: "alice.example.com")

	///The AT Protocol OAuth profile requires `state` on the authorization request,
	///even though PKCE alone would satisfy plain OAuth 2.1. Most authorization
	///servers don't enforce it (Cocoon does), so assert it here rather than rely
	///on an interop failure to catch a regression.
	@Test func parRequestIncludesState() async throws {
		let (parameters, _) = try await Self.pushedParameters(for: .did)

		let state = try #require(parameters.get(name: "state"))
		#expect(!state.isEmpty)
	}

	///`state` must be unguessable and never reused, or a replayed or forged
	///redirect could be accepted as the response to a later request.
	@Test func eachAuthorizeSendsFreshState() async throws {
		Issue.record("pending")
	}

	enum IdentityForm: CaseIterable {
		case did, handle
	}

	///`login_hint` tells the authorization server which account to sign in: the
	///DID for a `.did` identity, since it was verified during resolution, and
	///the handle for a `.handle` identity.
	@Test(arguments: IdentityForm.allCases)
	func parRequestIncludesLoginHint(_ form: IdentityForm) async throws {
		let (parameters, did) = try await Self.pushedParameters(for: form)

		let expected =
			switch form {
			case .did: did.rawValue
			case .handle: Self.handle.rawValue
			}
		#expect(parameters.get(name: "login_hint") == expected)
	}

	///Runs `authorize()` against a mock PDS that is its own authorization
	///server, halting once the user would be sent to the browser, and returns
	///the form parameters of the pushed authorization request.
	static func pushedParameters(
		for form: IdentityForm
	) async throws -> (FormParameters, Atproto.DID) {
		let atmosphere = MockAtmosphere()
		let did = try await atmosphere.createDid(handle: handle)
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

		//stop the flow here; we only care about what was pushed
		let client = try await atmosphere.mockClient(
			userAuthenticator: AuthHarness.failingUserAuthenticator
		)

		let identity: AuthIdentity =
			switch form {
			case .did: .did(did)
			case .handle: .handle(handle)
			}
		await #expect(throws: OAuthClientError.self) {
			try await client.authorize(identity: identity)
		}
		#expect(await authorizationServer.fetcher.allRequested)

		let parRequest = try await authorizationServer.fetcher
			.firstRequest(for: parUrl, method: .post)
		return (FormParameters(parsing: try #require(parRequest.body)), did)
	}
}
