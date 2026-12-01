//
//  AuthorizationCallbackStateTests.swift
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

///The callback must carry the `state` sent in the pushed authorization request,
///so a redirect that wasn't issued for this authorization is refused before any
///authorization code is exchanged.
struct AuthorizationCallbackStateTests {
	@Test func callbackWithMismatchedStateIsRejected() async throws {
		Issue.record("pending")
	}

	@Test func callbackWithMissingStateIsRejected() async throws {
		Issue.record("pending")
	}

	///Control for the two rejections: a callback echoing the pushed `state` gets
	///past the state check to the token request, so the harness builds a callback
	///the client would otherwise accept.
	@Test func callbackWithMatchingStateReachesTokenRequest() async throws {
		Issue.record("pending")
	}
}
