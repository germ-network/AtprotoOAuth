//
//  AtprotoOAuthSession.swift
//  AtprotoOAuth
//
//  Created by Mark @ Germ on 2/28/26.
//

import AtprotoClient
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import Logging
import OAuth4Swift

import struct HTTPTypes.HTTPFields

/// Internal implementation of an `OAuth.SessionCapabilities` and `OAuth.DPoP.Signing`
/// object for atproto, hidden inside `AtprotoOAuthAgent`.
///
/// This prevents a client from accidentally using what is intended as the conformance hooks
/// for default protocol implementations, not public API.
actor AtprotoOAuthSession {
	static let logger = Logger(label: "AtprotoOAuthAgent")

	nonisolated let did: Atproto.DID
	nonisolated let resolver: Atproto.Resolver
	let clientId: String
	//OAuth.ClientAuth.Authenticable requires exactly this type
	nonisolated var authFetcher: HTTPFetcher { redirectRefusingFetcher }
	private let redirectRefusingFetcher: any RedirectRefusingHTTPFetcher

	enum State {
		case active(OAuth.SessionState)
		case refreshing(
			Task<OAuth.AccessToken, Error>,
			previous: OAuth.SessionState
		)
		case expired

		init(archive: OAuth.SessionState.Archive?) throws {
			if let archive {
				self = .active(
					try .init(
						archive: archive,
						dpopDecoder: OAuth.DPoP.decodeAtproto
					)
				)
			} else {
				self = .expired
			}
		}
	}
	var state: State
	//we require one, so get the reference to the state in the SessionState at restore (or throw)
	nonisolated let dpopKey: OAuth.DPoP.Key

	private let saveStream: AsyncStream<OAuth.SessionState.TokenState?>
	private let saveContinuation: AsyncStream<OAuth.SessionState.TokenState?>.Continuation
	let updateStream: AsyncStream<AtprotoOAuthAgent.StateUpdate>
	private let updateContinuation: AsyncStream<AtprotoOAuthAgent.StateUpdate>.Continuation

	private let clientAuth = OAuth.ClientAuth.None()

	private init?(
		did: Atproto.DID,
		clientId: String,
		state: State,
		authFetcher: any RedirectRefusingHTTPFetcher,
		atprotoResolver: Atproto.Resolver
	) throws {
		guard case .active(let sessionState) = state else {
			return nil
		}
		let dpopState = try sessionState.dPoPState.unwrapped
		dpopState.nonceCache.countLimit = 25

		self.did = did
		self.clientId = clientId
		self.state = state
		self.redirectRefusingFetcher = authFetcher
		self.resolver = atprotoResolver
		self.dpopKey = dpopState.signingKey

		(
			saveStream,
			saveContinuation
		) = AsyncStream<OAuth.SessionState.TokenState?>
			.makeStream(bufferingPolicy: .bufferingNewest(1))

		(updateStream, updateContinuation) = AsyncStream<AtprotoOAuthAgent.StateUpdate>
			.makeStream(bufferingPolicy: .bufferingNewest(1))
	}

	var sessionState: OAuth.SessionState? {
		switch state {
		case .active(let sessionState):
			sessionState
		case .refreshing(_, previous: let sessionState):
			sessionState
		case .expired:
			nil
		}
	}
}

extension AtprotoOAuthSession {
	static func restore(
		archive: AtprotoOAuthAgent.Archive,
		clientId: String,
		authFetcher: any RedirectRefusingHTTPFetcher,
		atprotoResolver: Atproto.Resolver
	) throws -> (
		AtprotoOAuthSession,
		AsyncStream<OAuth.SessionState.TokenState?>
	) {
		let session = try AtprotoOAuthSession(
			archive: archive,
			clientId: clientId,
			authFetcher: authFetcher,
			atprotoResolver: atprotoResolver
		).unwrapped
		return (session, session.saveStream)
	}

	private init?(
		archive: AtprotoOAuthAgent.Archive,
		clientId: String,
		authFetcher: any RedirectRefusingHTTPFetcher,
		atprotoResolver: Atproto.Resolver
	) throws {
		try self.init(
			did: .init(string: archive.did),
			clientId: clientId,
			state: .init(archive: archive.session),
			authFetcher: authFetcher,
			atprotoResolver: atprotoResolver
		)
	}
}

extension AtprotoOAuthSession {
	func response(
		_ requestComponents: XRPCRequestComponents
	) async throws -> HTTPDataResponse {
		let pdsUrl = try await getPDSUrl()

		let request = try requestComponents.constructUrl(serviceUrl: pdsUrl)

		return try await authResponse(for: request)
	}
}

extension AtprotoOAuthSession: OAuth.SessionCapabilities {
	/// The metadata of the account's current authorization server.
	///
	/// Implemented as a getter, not a cached property, so that we ensure we get
	/// a current value when we need it (subject to HTTP caching).
	/// We check the returned issuer against the issuer of the token at hand.
	///
	/// - Throws: `OAuthClientError.issuingServerMismatch` if the account's
	///   current server did not issue this session, or
	///   `OAuthSessionError.sessionInactive` if the session has ended.
	var authServerMetadata: AuthServerMetadata {
		get async throws {
			guard let issuer = sessionState?.issuingServer else {
				throw OAuthSessionError.sessionInactive
			}
			let (metadata, _) = try await AtprotoOAuthUtils.getAuthorizationServerURL(
				pdsServiceEndpoint: getPDSUrl(),
				authFetcher: redirectRefusingFetcher
			)
			guard metadata.issuer == issuer else {
				throw OAuthClientError.issuingServerMismatch(
					issuer, metadata.issuer)
			}
			return metadata
		}
	}

	var authToken: OAuth.AccessToken {
		get async throws {
			switch state {
			case .active(let sessionState):
				return sessionState.tokenState.accessToken
			case .refreshing(let refreshTask, previous: _):
				return try await refreshTask.value
			case .expired:
				throw OAuthSessionError.sessionInactive
			}
		}
	}

	func startRefresh(
		continueCondition: (OAuth.RefreshToken?) -> Bool,
		refreshClosure:
			@escaping (
				OAuth.SessionState.Snapshot,
				OAuth.RefreshToken
			) async throws -> OAuth.SessionState.TokenState?
	) -> Task<OAuth.AccessToken, Error>? {
		switch state {
		case .refreshing(let task, previous: _):
			return task
		case .expired:
			return nil
		case .active(let sessionState):
			guard continueCondition(sessionState.tokenState.refreshToken) else {
				Self.logger.notice("Skipping refresh")
				return nil
			}
			//get sendable objects from the mutable sessionState
			let snapshot = sessionState.snapshot
			guard let refreshToken = sessionState.tokenState.refreshToken else {
				//can't refresh without a refresh token
				return nil
			}

			let newTask = Task {
				let newTokenState: OAuth.SessionState.TokenState?
				do {
					newTokenState = try await refreshClosure(
						snapshot,
						refreshToken
					)
				} catch OAuthClientError.issuingServerMismatch(
					let expected, let got)
				{
					Self.logger.notice(
						"account moved from \(expected) to \(got), ending session"
					)
					newTokenState = nil
				} catch OAuth.Errors.refreshNotSupported {
					//the server will never honor a refresh, so an expired
					//access token can't recover - terminate instead of
					//looping on 401s
					let accessToken = sessionState.tokenState.accessToken
					if let expiry = accessToken.expiry,
						expiry.timeIntervalSinceNow <= 0
					{
						saveContinuation.yield(nil)
						state = .expired
						updateContinuation.yield(.loggedOut)
						throw OAuthSessionError.sessionInactive
					}
					state = .active(sessionState)
					Self.logger.notice(
						"refresh not supported by server, keeping valid access token"
					)
					return accessToken
				} catch {
					//return to previous. If auth was actually unauthorized
					//oauth4swift would return nil to signal we terminate the session
					state = .active(sessionState)
					Self.logger.notice(
						"refresh failed with error \(error), restoring previous state"
					)
					return sessionState.tokenState.accessToken
				}

				saveContinuation.yield(newTokenState)

				if let newTokenState {
					sessionState.updated(tokenState: newTokenState)
					state = .active(sessionState)

					return sessionState.tokenState.accessToken
				} else {
					state = .expired
					updateContinuation.yield(.loggedOut)
					throw OAuthSessionError.sessionInactive
				}
			}

			state = .refreshing(newTask, previous: sessionState)

			return newTask
		}
	}

	var tokenRefreshOptions: OAuth.TokenRefreshOptions {
		TokenRefreshOptions(did: did)
	}
}

extension AtprotoOAuthSession: OAuth.DPoP.Signing {

	func getNonce(origin: String) -> OAuth.DPoP.IndexedNonce? {
		sessionState?.dPoPState?.getNonce(origin: origin)
	}

	func cacheNonce(
		response: HTTPDataResponse,
		requestUrl: URL
	) throws {
		try sessionState?.dPoPState?
			.cacheNonce(response: response, requestUrl: requestUrl)
	}

}

extension AtprotoOAuthSession {
	func getPDSUrl() async throws -> URL {
		try await self.resolver.resolve(did: did).unwrapped.pdsUrl
	}
}

extension AtprotoOAuthSession: OAuth.ClientAuth.Authenticable {
	nonisolated var tokenEndpointAuthMethod: OAuth.ClientAuth.TokenEndpointMethods {
		.none
	}

	func authenticate(inputs: OAuth.ClientAuth.Inputs) async throws -> (
		FormParameters,
		HTTPFields
	) {
		try await clientAuth.authenticate(clientId: clientId, inputs: inputs)
	}
}
