//
//  OAuthClient.swift
//  AtprotoOAuth
//
//  Created by Mark @ Germ on 4/7/26.
//

import AtprotoClient
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import OAuth4Swift

import struct HTTPTypes.HTTPFields

//encapsulate the objects needed to authorize and restore a session
public struct AtprotoOAuthClient: Sendable {
	public let clientInfo: OAuth.ClientInfo
	public let resolver: Atproto.Resolver
	/// The fetcher for OAuth requests and a restored session's PDS requests. It
	/// must refuse redirects, so that a server we checked can't pass our
	/// requests on to one we didn't.
	public let authFetcher: any RedirectRefusingHTTPFetcher
	public let userAuthenticator: UserAuthenticator

	public init(
		clientInfo: OAuth.ClientInfo,
		resolver: Atproto.Resolver,
		authFetcher: any RedirectRefusingHTTPFetcher,
		userAuthenticator: @escaping UserAuthenticator
	) {
		self.clientInfo = clientInfo
		self.resolver = resolver
		self.authFetcher = authFetcher
		self.userAuthenticator = userAuthenticator
	}
}

extension AtprotoOAuthClient {
	public func authorize(
		identity: AuthIdentity,
	) async throws -> (OAuth.SessionState.Archive, Atproto.DID) {
		let didDoc: Atproto.DIDDocument.Verified
		switch identity {
		case .did(let did):
			didDoc =
				try await resolver
				.verifiedResolve(atIdentifier: .did(did)).unwrapped

		case .handle(let handle):
			didDoc =
				try await resolver
				.verifiedResolve(handle: handle)
				.unwrapped
		}
		let additionalParameters = FormParameters(
			["login_hint": identity.serverHint]
		)

		let (authServerMetadata, authorizationServerUrl) =
			try await AtprotoOAuthUtils.getAuthorizationServerURL(
				pdsServiceEndpoint: didDoc.document.pdsUrl,
				authFetcher: authFetcher
			)

		// atproto OAuth requires `state`; oauth4swift checks the callback against it
		let state = UUID().uuidString

		let authorizer = Authorizer(
			clientId: clientInfo.clientId,
			authorizeInputs:
				.init(
					clientInfo: clientInfo,
					authServerMetadata: authServerMetadata,
					authEndpoint: authorizationServerUrl,
					inputToken: state,
					additionalParameters: additionalParameters,
					userAuthenticator: userAuthenticator,
					tokenAuthOptions: .init(
						justResolved: didDoc.did,
						resolver: resolver,
						authFetcher: authFetcher
					),

				),
			authFetcher: authFetcher,
		)

		return try await authorizer.performUserAuthentication()
	}

	actor Authorizer: OAuth.Authorizer, OAuth.DPoP.Signing {
		let clientId: String
		let authorizeInputs: OAuth.AuthorizeInputs<TokenAuthOptions>
		//OAuth.Authorizer requires exactly this type
		let authFetcher: any HTTPFetcher

		//for client auth
		nonisolated public let tokenEndpointAuthMethod:
			OAuth.ClientAuth.TokenEndpointMethods =
				.none
		let clientAuth = OAuth.ClientAuth.None()

		//for dpop
		let dpopState = OAuth.DPoP.State(
			signingKey: .generateP256(),
			decoder: OAuth.DPoP.decodeAtproto(dataResponse:requestUrl:)
		)

		public init(
			clientId: String,
			authorizeInputs: OAuth.AuthorizeInputs<TokenAuthOptions>,
			authFetcher: any RedirectRefusingHTTPFetcher,
		) {
			self.clientId = clientId
			self.authorizeInputs = authorizeInputs
			self.authFetcher = authFetcher
		}
	}
}

//OAuth.ClientAuth.Authenticable
extension AtprotoOAuthClient.Authorizer {
	func authenticate(inputs: OAuth.ClientAuth.Inputs) async throws -> (
		FormParameters,
		HTTPFields
	) {
		try await clientAuth.authenticate(
			clientId: clientId,
			inputs: inputs
		)
	}

	nonisolated var clientAuthArchive: Data? {
		nil
	}
}

extension AtprotoOAuthClient.Authorizer {
	var dpopKey: OAuth.DPoP.Key {
		dpopState.signingKey
	}

	func getNonce(origin: String) -> OAuth.DPoP.IndexedNonce? {
		dpopState.getNonce(origin: origin)
	}

	func cacheNonce(response: HTTPDataResponse, requestUrl: URL) throws {
		try dpopState.cacheNonce(response: response, requestUrl: requestUrl)
	}
}

extension AtprotoOAuthClient {
	public func restore(
		archive: AtprotoOAuthAgent.Archive,
	) throws -> (
		AtprotoOAuthAgent,
		AsyncStream<OAuth.SessionState.TokenState?>
	) {
		try AtprotoOAuthAgent
			.restore(
				archive: archive,
				clientId: clientInfo.clientId,
				authFetcher: authFetcher,
				atprotoResolver: resolver
			)
	}
}
