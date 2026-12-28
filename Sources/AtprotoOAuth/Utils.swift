//
//  AtprotoOAuthUtils.swift
//  AtprotoOAuth
//
//  Created by Anna Mistele on 4/9/26.
//

import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import OAuth4Swift

public struct AtprotoOAuthUtils {
	public static func getAuthorizationServerURL(
		pdsServiceEndpoint: URL,
		authFetcher: any RedirectRefusingHTTPFetcher
	) async throws -> (AuthServerMetadata, URL) {
		guard
			let components = URLComponents(
				url: pdsServiceEndpoint,
				resolvingAgainstBaseURL: false)
		else {
			throw OAuthClientError.missingUrlHost
		}
		guard components.user == nil, components.password == nil else {
			throw OAuthClientError.pdsEndpointHasUserInfo
		}

		// A PDS publishes its origin as its resource identifier and issuer, so
		// discover by origin however the DID document spells the endpoint.
		let pdsOrigin = try URL(string: pdsServiceEndpoint.origin).unwrapped

		// If the pdsServiceEndpoint represents resource server metadata for the PDS
		if let authURL = try await urlAsResourceServer(
			pdsServiceEndpoint: pdsOrigin,
			authFetcher: authFetcher
		) {
			return authURL
		}

		// If the pdsServiceEndpoint represents authorization server metadata for the PDS
		return try await urlAsAuthServer(
			pdsServiceEndpoint: pdsOrigin,
			authFetcher: authFetcher
		)
	}

	// Treat the PDS service endpoint as a resource server
	private static func urlAsResourceServer(
		pdsServiceEndpoint: URL,
		authFetcher: any RedirectRefusingHTTPFetcher
	) async throws -> (AuthServerMetadata, URL)? {
		// We start with a resource server so missing metadata is a throwing error
		let pdsResourceMetadata = try await OAuth.discoverProtectedResource(
			resource: pdsServiceEndpoint,
			fetcher: authFetcher
		)

		//https://datatracker.ietf.org/doc/html/rfc7518#section-3.1
		//PDS doesn't actually fill this field, so we only check it if present
		if let supportedAlgs = pdsResourceMetadata.dpopSigningAlgValuesSupported {
			guard supportedAlgs.contains("ES256") else {
				throw OAuthSessionError.unsupportedDpopSigningAlgorithm
			}
		}

		// Return nil if there is not a single auth server
		guard
			let authServers = pdsResourceMetadata.authorizationServers,
			authServers.count == 1,
			let authorizationServerString = authServers.first
		else {
			return nil
		}

		// Throw an error if there is an auth server but it doesn't parse to a URL
		guard let authorizationServerUrl = URL(string: authorizationServerString) else {
			throw OAuthClientError.missingUrlHost
		}

		//not a valid auth server unless we can get metadata from it
		let pdsAuthMetadata = try await OAuth.discoverAuthorizationServer(
			issuer: authorizationServerUrl,
			fetcher: authFetcher
		)

		return (pdsAuthMetadata, authorizationServerUrl)
	}

	// Treat the PDS service endpoint as an authorization server
	private static func urlAsAuthServer(
		pdsServiceEndpoint: URL,
		authFetcher: any RedirectRefusingHTTPFetcher
	) async throws -> (AuthServerMetadata, URL) {
		let pdsAuthMetadata = try await OAuth.discoverAuthorizationServer(
			issuer: pdsServiceEndpoint,
			fetcher: authFetcher
		)

		//https://datatracker.ietf.org/doc/html/rfc7518#section-3.1
		//PDS doesn't actually fill this field, so we only check it if present
		if let supportedAlgs = pdsAuthMetadata.dpopSigningAlgValuesSupported {
			guard supportedAlgs.contains("ES256") else {
				throw OAuthSessionError.unsupportedDpopSigningAlgorithm
			}
		}

		return (pdsAuthMetadata, pdsServiceEndpoint)
	}
}
