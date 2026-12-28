//
//  RedirectRefusalTests.swift
//  AtprotoOAuth
//

import AtprotoOAuth
import AtprotoOAuthMocks
import GermConvenienceHTTP
import Testing

struct RedirectRefusalTests {
	/// A followed redirect could carry a token to a server we never checked, so
	/// a fetcher that may follow one must not be accepted. The annotation is the
	/// test: it doesn't compile if the client's fetcher is any `HTTPFetcher`.
	@Test func clientOnlyHoldsFetcherThatRefusesRedirects() async throws {
		let fetcher: any RedirectRefusingHTTPFetcher =
			try await MockAtmosphere().mockClient.authFetcher
		#expect(fetcher is MockAtmosphere)
	}
}
