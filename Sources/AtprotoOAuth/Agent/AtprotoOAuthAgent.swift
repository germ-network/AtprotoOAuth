//
//  AtprotoOAuthAgent.swift
//  AtprotoOAuth
//

import AtprotoClient
import AtprotoTypes
import Foundation
import GermConvenience
import GermConvenienceHTTP
import OAuth4Swift

/// A signed-in account's OAuth session.
public final class AtprotoOAuthAgent: Sendable {
	// This class is just a forwarding wrapper for the session, so that we can expose
	// only its API and not the component protocol requirements
	// of OAuth.SessionCapabilities and OAuth.DPoP.Signing.
	let session: AtprotoOAuthSession

	private init(session: AtprotoOAuthSession) {
		self.session = session
	}

	public var authenticatedDID: Atproto.DID { session.did }

	public enum StateUpdate: Sendable {
		case loggedOut
	}
	public var updateStream: AsyncStream<StateUpdate> { session.updateStream }

	/// The current access token, waiting for any refresh in flight.
	///
	/// - Throws: `OAuthSessionError.sessionInactive` if the session has ended.
	public var authToken: OAuth.AccessToken {
		get async throws { try await session.authToken }
	}

	/// Starts a refresh, or joins one in flight.
	///
	/// The refresh token is only sent to the server that issued it: if the
	/// account has moved to another authorization server, the session ends.
	///
	/// - Parameter debounce: Skips the refresh if the last one was within this
	///   interval.
	/// - Returns: A task to optionally await, or `nil` if no refresh started.
	@discardableResult
	public func refresh(
		debounce: TimeInterval? = nil
	) async throws -> Task<OAuth.AccessToken, Error>? {
		try await session.refresh(debounce: debounce)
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
		let (session, saveStream) = try AtprotoOAuthSession.restore(
			archive: archive,
			clientId: clientId,
			authFetcher: authFetcher,
			atprotoResolver: atprotoResolver
		)
		return (.init(session: session), saveStream)
	}
}

extension AtprotoOAuthAgent: Atproto.AuthPDSAgent {
	public var did: Atproto.DID { session.did }

	public func response(
		_ requestComponents: XRPCRequestComponents
	) async throws -> HTTPDataResponse {
		try await session.response(requestComponents)
	}
}
