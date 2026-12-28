//
//  AtprotoOAuthAgent.swift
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

public actor AtprotoOAuthAgent {
	static let logger = Logger(label: "AtprotoOAuthAgent")

	public nonisolated let authenticatedDID: Atproto.DID
	public nonisolated var repo: Atproto.DID { authenticatedDID }
	public nonisolated let resolver: Atproto.Resolver
	public let clientId: String
	//OAuth.ClientAuth.Authenticable requires exactly this type
	public nonisolated var authFetcher: HTTPFetcher { redirectRefusingFetcher }
	private let redirectRefusingFetcher: any RedirectRefusingHTTPFetcher

	package enum State {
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
	package var state: State
	//we require one, so get the reference to the state in the SessionState at restore (or throw)
	public nonisolated let dpopKey: OAuth.DPoP.Key

	private let saveStream: AsyncStream<OAuth.SessionState.TokenState?>
	private let saveContinuation: AsyncStream<OAuth.SessionState.TokenState?>.Continuation
	public enum StateUpdate: Sendable {
		case loggedOut
	}
	public let updateStream: AsyncStream<StateUpdate>
	private let updateContinuation: AsyncStream<StateUpdate>.Continuation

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

		self.authenticatedDID = did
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

		(updateStream, updateContinuation) = AsyncStream<StateUpdate>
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

extension AtprotoOAuthAgent {
	/// The persisted session handle: the DID plus an optional session archive.
	///
	/// The session archive carries its own `@SecretField` secrets — oauth4swift
	/// holds the DPoP P-256 scalar and the access/refresh token values in
	/// `SecretBytes` — so `Archive` encodes only through `swift-secret-bytes`'
	/// `SecretArchive` (`try SecretArchive(encoding: archive)` /
	/// `.decode(Archive.self)`); any other coder throws rather than writing a
	/// private scalar or a token plainly.
	public struct Archive: Sendable, Codable {
		let did: String
		public var session: OAuth.SessionState.Archive?

		public init(did: String, session: OAuth.SessionState.Archive?) {
			self.did = did
			self.session = session
		}
	}

	package static func restore(
		archive: Archive,
		clientId: String,
		authFetcher: any RedirectRefusingHTTPFetcher,
		atprotoResolver: Atproto.Resolver
	) throws -> (
		AtprotoOAuthAgent,
		AsyncStream<OAuth.SessionState.TokenState?>
	) {
		let session = try AtprotoOAuthAgent(
			archive: archive,
			clientId: clientId,
			authFetcher: authFetcher,
			atprotoResolver: atprotoResolver
		).unwrapped
		return (session, session.saveStream)
	}

	private init?(
		archive: Archive,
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

extension AtprotoOAuthAgent: Atproto.AuthPDSAgent {
	public nonisolated var did: AtprotoTypes.Atproto.DID {
		repo
	}

	public func response(
		_ requestComponents: XRPCRequestComponents
	) async throws -> HTTPDataResponse {
		let pdsUrl = try await getPDSUrl()

		let request = try requestComponents.constructUrl(serviceUrl: pdsUrl)

		return try await authResponse(for: request)
	}
}

extension AtprotoOAuthAgent: OAuth.SessionCapabilities {
	/// The metadata of the account's current authorization server.
	///
	/// Implemented as a getter, not a cached property, so that we ensure we get
	/// a current value when we need it (subject to HTTP caching).
	/// We check the returned issuer against the issuer of the token at hand.
	///
	/// - Throws: `OAuthClientError.issuingServerMismatch` if the account's
	///   current server did not issue this session, or
	///   `OAuthSessionError.sessionInactive` if the session has ended.
	public var authServerMetadata: AuthServerMetadata {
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

	public var authToken: OAuth.AccessToken {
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

	public func startRefresh(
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

	public var tokenRefreshOptions: OAuth.TokenRefreshOptions {
		TokenRefreshOptions(did: did)
	}
}

extension AtprotoOAuthAgent: OAuth.DPoP.Signing {

	public func getNonce(origin: String) -> OAuth.DPoP.IndexedNonce? {
		sessionState?.dPoPState?.getNonce(origin: origin)
	}

	public func cacheNonce(
		response: HTTPDataResponse,
		requestUrl: URL
	) throws {
		try sessionState?.dPoPState?
			.cacheNonce(response: response, requestUrl: requestUrl)
	}

}

extension AtprotoOAuthAgent {
	func getPDSUrl() async throws -> URL {
		try await self.resolver.resolve(did: repo).unwrapped.pdsUrl
	}
}

extension AtprotoOAuthAgent: OAuth.ClientAuth.Authenticable {
	public nonisolated var tokenEndpointAuthMethod: OAuth.ClientAuth.TokenEndpointMethods {
		.none
	}

	public func authenticate(inputs: OAuth.ClientAuth.Inputs) async throws -> (
		FormParameters,
		HTTPFields
	) {
		try await clientAuth.authenticate(clientId: clientId, inputs: inputs)
	}
}
