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

///A DPoP proof without an `Authorization` header is unauthenticated only where
///that is legitimate: PAR and token requests to an authorization server, sent
///before there is an access token. Anywhere else it means the client dropped its
///access token, and MockAtmosphere must fail the request so tests catch it.
struct MockAtmosphereAuthTests {
	@Test func dpopProofWithoutAuthorizationIsRejectedByPDS() async throws {
		Issue.record("pending")
	}

	@Test func dpopProofWithoutAuthorizationIsAcceptedByEntryway() async throws {
		Issue.record("pending")
	}
}
