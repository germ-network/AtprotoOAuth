//
//  OAuthClient+Interface.swift
//  AtprotoOAuth
//
//  Created by Mark @ Germ on 2/17/26.
//

import AtprotoClient
import AtprotoTypes
import Crypto
import Foundation
import GermConvenience
import OAuth4Swift

//Germ will always do pre-processing so we will know did,
//but you can start from handle
public enum AuthIdentity: Sendable {
	case handle(Atproto.Handle)
	case did(Atproto.DID)

	var serverHint: String {
		switch self {
		case .handle(let handle):
			handle.rawValue
		case .did(let did):
			did.rawValue
		}
	}
}

extension Atproto {
	package struct TokenError: Hashable, Sendable, Codable {
		let error: String
		let errorDescription: String

		enum CodingKeys: String, CodingKey {
			case error
			case errorDescription = "error_description"
		}
	}
}
