//
//  ProtectedResourceDiscoveryTests.swift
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

///A DID document's PDS endpoint is discovered by its origin, as Bluesky's
///resolver does, so a PDS publishing its bare origin as `resource` is found
///however the endpoint is spelled in the DID document.
struct ProtectedResourceDiscoveryTests {
	enum EndpointSpelling: CaseIterable {
		case trailingSlash
		case uppercaseHost
		case uppercaseScheme
		case defaultPort
		case nonRootPath
	}

	@Test(arguments: EndpointSpelling.allCases)
	func discoveryUsesEndpointOrigin(_ spelling: EndpointSpelling) async throws {
		Issue.record("pending")
	}

	///A PDS that names no single authorization server is tried as its own, and
	///an issuer is an origin, so the fallback discovers and returns the origin too.
	@Test func authorizationServerFallbackUsesEndpointOrigin() async throws {
		Issue.record("pending")
	}

	///No PDS endpoint legitimately carries credentials, and taking the origin
	///would silently drop them, so such an endpoint is refused rather than used.
	@Test(arguments: ["user@", ":pass@", "user:pass@"])
	func endpointWithUserInfoIsRejected(_ userInfo: String) async throws {
		Issue.record("pending")
	}
}
