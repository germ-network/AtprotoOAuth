//
//  ProtectedResourceDiscoveryTests.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoClientMocks
import AtprotoOAuthMocks
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import GermConvenienceMocks
import OAuth4Swift
import Testing

@testable import AtprotoOAuth

/// A DID document's PDS endpoint is discovered by its origin, as Bluesky's
/// resolver does, so a PDS publishing its bare origin as `resource` is found
/// however the endpoint is spelled in the DID document.
struct ProtectedResourceDiscoveryTests {
	static let handle = try! Atproto.Handle(string: "alice.example.com")

	enum EndpointSpelling: CaseIterable {
		case trailingSlash
		case uppercaseHost
		case uppercaseScheme
		case defaultPort
		case nonRootPath
	}

	@Test(arguments: EndpointSpelling.allCases)
	func discoveryUsesEndpointOrigin(_ spelling: EndpointSpelling) async throws {
		//behind an entryway, so the authorization server's host differs from the
		//PDS's, and finding it proves the protected resource path was taken
		let atmosphere = MockAtmosphere()
		let entryway = try await atmosphere.createEntryway()
		let did = try await entryway.createDid(handle: Self.handle)
		let pdsUrl = try await #require(atmosphere.resolve(did: did)).pdsUrl
		let host = try #require(pdsUrl.host())

		let spelled: String =
			switch spelling {
			case .trailingSlash: "https://\(host)/"
			case .uppercaseHost: "https://\(host.uppercased())"
			case .uppercaseScheme: "HTTPS://\(host)"
			case .defaultPort: "https://\(host):443"
			case .nonRootPath: "https://\(host)/some/path"
			}

		let (_, authorizationServerUrl) =
			try await AtprotoOAuthUtils.getAuthorizationServerURL(
				pdsServiceEndpoint: try #require(URL(string: spelled)),
				authFetcher: atmosphere
			)
		#expect(authorizationServerUrl == entryway.authorizationServer.issuerUrl)
	}

	/// A PDS that names no single authorization server is tried as its own, and
	/// an issuer is an origin, so the fallback discovers and returns the origin too.
	@Test func authorizationServerFallbackUsesEndpointOrigin() async throws {
		let authorizationServer = try MockAS()
		let issuerUrl = authorizationServer.issuerUrl
		await authorizationServer.fetcher
			.on(
				issuerUrl.appending(path: ".well-known/oauth-protected-resource"),
				method: .get
			)
			.always(
				.success(
					.status(
						.ok,
						data:
							#"{"resource":"\#(issuerUrl.absoluteString)","authorization_servers":[]}"#
							.utf8Data
					)))

		let (_, authorizationServerUrl) =
			try await AtprotoOAuthUtils.getAuthorizationServerURL(
				pdsServiceEndpoint: try #require(
					URL(string: issuerUrl.absoluteString + "/")),
				authFetcher: authorizationServer.fetcher
			)
		#expect(authorizationServerUrl == issuerUrl)
	}

	/// No PDS endpoint legitimately carries credentials, and taking the origin
	/// would silently drop them, so such an endpoint is refused rather than used.
	@Test(arguments: ["user@", ":pass@", "user:pass@"])
	func endpointWithUserInfoIsRejected(_ userInfo: String) async throws {
		let atmosphere = MockAtmosphere()
		let did = try await atmosphere.createDid(handle: Self.handle)
		let pdsUrl = try await #require(atmosphere.resolve(did: did)).pdsUrl
		let host = try #require(pdsUrl.host())

		await #expect(throws: OAuthClientError.pdsEndpointHasUserInfo) {
			try await AtprotoOAuthUtils.getAuthorizationServerURL(
				pdsServiceEndpoint: try #require(
					URL(string: "https://\(userInfo)\(host)")),
				authFetcher: atmosphere
			)
		}
	}
}
