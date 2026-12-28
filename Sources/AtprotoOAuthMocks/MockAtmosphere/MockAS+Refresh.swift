//
//  MockAS+Refresh.swift
//  AtprotoOAuth
//

import AtprotoClientMocks
import AtprotoTypes
import Foundation
import GermConvenienceHTTP
import GermConvenienceMocks

extension MockAS {
	/// Answers every token request with these tokens, issued to `did`.
	///
	/// A refresh only reaches the session's issuer, so give the session under
	/// test this server's `issuerUrl` as its `issuingServer`.
	public func acceptRefresh(
		for did: Atproto.DID,
		accessToken: String,
		refreshToken: String,
		scopes: [String] = ["atproto"]
	) async throws {
		let body = try JSONSerialization.data(withJSONObject: [
			"access_token": accessToken,
			"refresh_token": refreshToken,
			"token_type": "DPoP",
			"expires_in": 300,
			"scope": scopes.joined(separator: " "),
			"sub": did.rawValue,
		])
		await answerTokenRequests(with: .ok(body))
	}

	/// Answers every token request with `invalid_grant`, which ends the session.
	///
	/// A refresh only reaches the session's issuer, so give the session under
	/// test this server's `issuerUrl` as its `issuingServer`.
	public func rejectRefresh() async {
		await answerTokenRequests(
			with: .status(.badRequest, data: Data(#"{"error":"invalid_grant"}"#.utf8)))
	}

	private func answerTokenRequests(with response: HTTPDataResponse) async {
		await fetcher
			.on(url(for: .token), method: .post)
			.always(.success(response))
	}
}
