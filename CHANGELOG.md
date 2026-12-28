# @germ-network/atprotooauth

## 0.10.0

### Minor Changes

- [#104](https://github.com/germ-network/AtprotoOAuth/pull/104) [`50dba61`](https://github.com/germ-network/AtprotoOAuth/commit/50dba61728e8baf521f0143d0bfec211dd59e55e) Thanks [@germ-mark](https://github.com/germ-mark)! - **Breaking:** `AtprotoOAuthAgent` no longer exposes the OAuth machinery behind it. It is now a final class over an internal actor, and it no longer conforms to oauth4swift's `OAuth.SessionCapabilities`, `OAuth.DPoP.Signing` or `OAuth.ClientAuth.Authenticable`.

  - `refresh(debounce:)` is now `async`, so a call from an extension on the agent needs `await`. It is declared in this package, so with `MemberImportVisibility` a file that calls it must import `AtprotoOAuth`.
  - `startRefresh`, `authServerMetadata`, `authResponse(for:)`, `authenticate`, `getNonce`, `cacheNonce`, `tokenRefreshOptions`, `tokenEndpointAuthMethod`, `authorizationCodeGrantRequest` and `revocationRequest` are removed from the agent, with no replacement.
  - `updateStream` is no longer isolated, so reading it doesn't need `await`.
  - `repo` is removed; use `did`. `resolver`, `clientId`, `authFetcher` and `dpopKey` are removed.

  `AtprotoOAuthMocks` adds `MockAS.acceptRefresh(for:accessToken:refreshToken:scopes:)` and `MockAS.rejectRefresh()`, so a test can drive a real refresh instead of calling `startRefresh`.

  Saved archives are unaffected.

- [#101](https://github.com/germ-network/AtprotoOAuth/pull/101) [`d471547`](https://github.com/germ-network/AtprotoOAuth/commit/d4715474ecc4a00a118d51f6378ec9146aaa29e9) Thanks [@germ-mark-llm](https://github.com/germ-mark-llm)! - A session's refresh token is now only sent to the authorization server that issued it. Each refresh rediscovers the account's server, and if the account has moved to another issuer the session ends: the save stream yields `nil` and the update stream `.loggedOut`, so the user can sign in again.

  **Breaking:** `AtprotoOAuthAgent.lazyServerMetadata` is removed.

- [#103](https://github.com/germ-network/AtprotoOAuth/pull/103) [`bf5f7d2`](https://github.com/germ-network/AtprotoOAuth/commit/bf5f7d2262f27fa7bee079230293eac7ffaf65d6) Thanks [@germ-mark-llm](https://github.com/germ-mark-llm)! - OAuth requests no longer go through a fetcher that may follow redirects, which could carry a token or a metadata lookup to a server that was never checked.

  **Breaking:** `AtprotoOAuthClient.init` and `AtprotoOAuthUtils.getAuthorizationServerURL` take `any RedirectRefusingHTTPFetcher` instead of `HTTPFetcher`. Pass `ManualRedirectFetcher()` in place of a `URLSession`, including `URLSession.manualRedirect()`. A session's PDS requests use the same fetcher, so if you passed one that follows redirects, a redirect from the PDS now throws instead of being followed.

## 0.9.0

### Minor Changes

- [#99](https://github.com/germ-network/AtprotoOAuth/pull/99) [`1a387a6`](https://github.com/germ-network/AtprotoOAuth/commit/1a387a602cced244571a41c155ee880cc26564eb) Thanks [@germ-mark](https://github.com/germ-mark)! - **Breaking:** `AuthIdentity.did(_:handle:)` is now `AuthIdentity.did(_:)`. The handle was no longer read; the DID is sent as `login_hint`. Callers drop the `handle:` argument.

- [#98](https://github.com/germ-network/AtprotoOAuth/pull/98) [`e3faaed`](https://github.com/germ-network/AtprotoOAuth/commit/e3faaed101b5f3bd7cd0a8e0ba6a3bed22aad705) Thanks [@ThisIsMissEm](https://github.com/ThisIsMissEm)! - Send the DID as `login_hint` for an `AuthIdentity.did` identity. The handle was preferred only because the Bluesky sign-in page displayed a raw DID (bluesky-social/atproto#4900), which is fixed. A `.handle` identity still sends the handle.

- [#98](https://github.com/germ-network/AtprotoOAuth/pull/98) [`e3faaed`](https://github.com/germ-network/AtprotoOAuth/commit/e3faaed101b5f3bd7cd0a8e0ba6a3bed22aad705) Thanks [@ThisIsMissEm](https://github.com/ThisIsMissEm)! - `MockAtmosphere` serves OAuth through the `MockAS` that each `MockPDS` now has (germ-network/AtprotoClient#74), so tests can script and inspect authorization server endpoints such as PAR. `createEntryway(serviceUrl:)` adds an authorization server on its own host with `Entryway.createDid(handle:)` putting DIDs behind it, `authorizationServer(for:)` returns a DID's `MockAS`, and `mockClient(userAuthenticator:)` takes a custom authenticator. A DPoP proof without an `Authorization` header is now treated as unauthenticated rather than rejected, but only for authorization server requests (PAR, token).

- [#98](https://github.com/germ-network/AtprotoOAuth/pull/98) [`e3faaed`](https://github.com/germ-network/AtprotoOAuth/commit/e3faaed101b5f3bd7cd0a8e0ba6a3bed22aad705) Thanks [@ThisIsMissEm](https://github.com/ThisIsMissEm)! - Require oauth4swift 0.10 and discover through `OAuth.discoverProtectedResource` and `OAuth.discoverAuthorizationServer` (germ-network/oauth4swift#87). The PDS endpoint from the DID document is normalized to its origin before discovery, as Bluesky's resolver does, so a trailing slash, path, uppercase host or default port no longer matters; the metadata's `resource` and `issuer` must then match that origin exactly. An endpoint carrying userinfo is refused.

### Patch Changes

- [#98](https://github.com/germ-network/AtprotoOAuth/pull/98) [`e3faaed`](https://github.com/germ-network/AtprotoOAuth/commit/e3faaed101b5f3bd7cd0a8e0ba6a3bed22aad705) Thanks [@ThisIsMissEm](https://github.com/ThisIsMissEm)! - Send the `state` parameter on the authorization request, as the AT Protocol OAuth profile requires. oauth4swift only generates `state` when the server lacks S256 PKCE, so it was never sent; `authorize()` now generates a fresh random value per call, which the callback is checked against.

## 0.8.1

### Patch Changes

- [#96](https://github.com/germ-network/AtprotoOAuth/pull/96) [`2e7dc12`](https://github.com/germ-network/AtprotoOAuth/commit/2e7dc12a6e788d9417478e0c71482832c4f192d3) Thanks [@germ-mark](https://github.com/germ-mark)! - Declare Logging and Crypto as direct dependencies of the targets that import them, so the products link when built as dynamic frameworks.

## 0.8.0

### Minor Changes

- [#94](https://github.com/germ-network/AtprotoOAuth/pull/94) [`219d1e3`](https://github.com/germ-network/AtprotoOAuth/commit/219d1e36a7b8063dc9ca9e153e628229a722d7a6) Thanks [@germ-mark](https://github.com/germ-mark)! - Require Swift 6.3 and oauth4swift 0.9.0, which no longer imports FoundationNetworking, and check in Android CI that the library does not link it.

- [#95](https://github.com/germ-network/AtprotoOAuth/pull/95) [`1c8f1f3`](https://github.com/germ-network/AtprotoOAuth/commit/1c8f1f31634b6c90954f0731e9ff10b1ae2a8219) Thanks [@germ-mark](https://github.com/germ-mark)! - Adopt Swift API Design Guidelines for optional unwrapping and URL-safe Base64 encoding.

### Patch Changes

- [#91](https://github.com/germ-network/AtprotoOAuth/pull/91) [`ec79488`](https://github.com/germ-network/AtprotoOAuth/commit/ec794881bb46600dbefd2c5c09d7418a789c5dcf) Thanks [@germ-mark](https://github.com/germ-mark)! - Require GermConvenience 0.11.0, whose `URLSession.manualRedirect()` (the recommended `authFetcher`) also refuses redirects on Linux and Android.

- [#93](https://github.com/germ-network/AtprotoOAuth/pull/93) [`87db908`](https://github.com/germ-network/AtprotoOAuth/commit/87db908773067affe6468191651c6712a1c3f79f) Thanks [@germ-mark](https://github.com/germ-mark)! - Require AtprotoClient 0.12.0 and GermConvenience 0.14.0, and depend on `GermConvenienceURLSession` from the tests that use `URLSession`. A `URLSession` conforms to `HTTPFetcher` from that product, so callers passing one as `authFetcher` add it.

## 0.7.0

### Minor Changes

- [#89](https://github.com/germ-network/AtprotoOAuth/pull/89) [`2960794`](https://github.com/germ-network/AtprotoOAuth/commit/2960794b991a17451e20117424e54be4622b335e) Thanks [@germ-mark](https://github.com/germ-mark)! - Rework the session-archive secret custody onto oauth4swift's own zeroizing
  custody (germ-network/oauth4swift#68).

  `OAuth.SessionState.Archive` now holds its secrets — the DPoP P-256 scalar and
  the access/refresh token values — as `@SecretField` `SecretBytes`, so
  `AtprotoOAuthAgent.Archive.session` carries them directly and
  `AtprotoOAuthAgent.Archive` encodes **only** through `swift-secret-bytes`'
  `SecretArchive` (`try SecretArchive(encoding: archive)` /
  `.decode(Archive.self)`); any other coder throws rather than writing a private
  scalar or a token plainly.

  This replaces the earlier `AtprotoOAuthAgent.SessionArchive` mirror (and its
  `SessionArchiveMappingError`), which existed only because oauth4swift carried
  its secrets as plain `Codable` — it is now unnecessary.

  **Breaking:** the platform floor rises to iOS 18 (swift-secret-bytes 0.5.0 and
  oauth4swift both floor there), and `AtprotoOAuthAgent.Archive.init(did:session:)`
  is no longer `throws` — it stores the (already-secret-bearing) oauth4swift
  archive directly.

## 0.6.2

### Patch Changes

- [#85](https://github.com/germ-network/AtprotoOAuth/pull/85) [`f91920b`](https://github.com/germ-network/AtprotoOAuth/commit/f91920ba65b3e4875ae0fbc369ed195c6fe0e29e) Thanks [@germ-mark](https://github.com/germ-mark)! - Re-pin `oauth4swift` to its 0.7.0 release, replacing the temporary
  revision pin the GermConvenienceHTTP-adoption fix ([#84](https://github.com/germ-network/AtprotoOAuth/issues/84)) shipped with —
  0.7.0 didn't exist yet at the time. A revision-pinned dependency also
  blocks this package from being consumed as a stable version by anything
  that itself needs a stable pin (SwiftPM refuses to resolve a
  stable-versioned package that transitively depends on an unstable one).

## 0.6.1

### Patch Changes

- [#80](https://github.com/germ-network/AtprotoOAuth/pull/80) [`235acff`](https://github.com/germ-network/AtprotoOAuth/commit/235acffa07de6663d56ce4b2d73f5734972dfe41) Thanks [@germ-mark](https://github.com/germ-mark)! - Handle `OAuth.Errors.refreshNotSupported` distinctly in `AtprotoOAuthAgent.startRefresh`: a valid access token preserves the session as before, but an expired one now transitions to `.expired` and emits `.loggedOut` instead of returning a stale token forever

- [#84](https://github.com/germ-network/AtprotoOAuth/pull/84) [`cfdcdaf`](https://github.com/germ-network/AtprotoOAuth/commit/cfdcdaf7d452d6c2136ed88b5bb657331f54baf2) Thanks [@germ-mark](https://github.com/germ-mark)! - Fix build against GermConvenience 0.8.0, which split `HTTPFetcher` and
  `HTTPDataResponse` out of the base `GermConvenience` library into a new
  `GermConvenienceHTTP` product. Adds the `GermConvenienceHTTP` product
  dependency to both targets and the matching import everywhere those types
  are used, and raises the floor to `from: "0.8.0"`.

  No public API change — this only restores buildability against current
  GermConvenience releases.

## 0.6.0

### Minor Changes

- [#78](https://github.com/germ-network/AtprotoOAuth/pull/78) [`e57f4c3`](https://github.com/germ-network/AtprotoOAuth/commit/e57f4c302a082fef5f77369117d6d3ea129def70) Thanks [@germ-mark](https://github.com/germ-mark)! - Add `MockAtmosphere.unfollow(subjectDid:from:)` — mirrors `follow`/`block`, delegating to `MockPDS.unfollow`. Lets tests undo a follow to construct a "not followed" social-graph state. Requires AtprotoClient 0.7.0 (the release that adds `unfollow`); the dependency floor is bumped to `from: "0.7.0"`.

## 0.5.11

### Patch Changes

- [#75](https://github.com/germ-network/AtprotoOAuth/pull/75) [`fbe89eb`](https://github.com/germ-network/AtprotoOAuth/commit/fbe89ebca6e5c21c3e90c463fea000c39fd0a864) Thanks [@germ-mark](https://github.com/germ-mark)! - Mock the public `app.bsky.graph.getFollowers` and `app.bsky.graph.getFollows` social-graph endpoints in MockBskyService

## 0.5.10

### Patch Changes

- [#73](https://github.com/germ-network/AtprotoOAuth/pull/73) [`185e975`](https://github.com/germ-network/AtprotoOAuth/commit/185e975a5032f566dc6530390c1cbdb78fb73f82) Thanks [@anna-germ](https://github.com/anna-germ)! - Rev AtprotoClient version

## 0.5.9

### Patch Changes

- [#71](https://github.com/germ-network/AtprotoOAuth/pull/71) [`8cf6ce1`](https://github.com/germ-network/AtprotoOAuth/commit/8cf6ce1012e1604c6caa0b9ce3cd46699d152f7e) Thanks [@germ-mark](https://github.com/germ-mark)! - add mock atmosphere block

## 0.5.8

### Patch Changes

- [#68](https://github.com/germ-network/AtprotoOAuth/pull/68) [`340a330`](https://github.com/germ-network/AtprotoOAuth/commit/340a330380b8a3a63442419e4af16b47b29bc066) Thanks [@anna-germ](https://github.com/anna-germ)! - Add known followers and relationships to demo app

- [#70](https://github.com/germ-network/AtprotoOAuth/pull/70) [`b9e7192`](https://github.com/germ-network/AtprotoOAuth/commit/b9e7192761fe70b9024e19d62066d5a2b7696ffb) Thanks [@germ-mark](https://github.com/germ-mark)! - add parameter (with default value) on atprotoOauthAgent.refresh to specify a debounce interval

- [#67](https://github.com/germ-network/AtprotoOAuth/pull/67) [`a902bef`](https://github.com/germ-network/AtprotoOAuth/commit/a902befa08a00ac7c556c9fa9b4fea4212f2c598) Thanks [@germ-mark](https://github.com/germ-mark)! - Validate the did's issuer

## 0.5.7

### Patch Changes

- [#65](https://github.com/germ-network/AtprotoOAuth/pull/65) [`20a7c39`](https://github.com/germ-network/AtprotoOAuth/commit/20a7c39844145e0f67005ece073f19d6337f8264) Thanks [@germ-mark](https://github.com/germ-mark)! - add mock atmosphere implementation of getrelationship

## 0.5.6

### Patch Changes

- [#63](https://github.com/germ-network/AtprotoOAuth/pull/63) [`80c06bb`](https://github.com/germ-network/AtprotoOAuth/commit/80c06bb3cb85aecc6cc33e052fdcaa7037e235ff) Thanks [@germ-mark](https://github.com/germ-mark)! - properly include base64 in mock target

## 0.5.5

### Patch Changes

- [#61](https://github.com/germ-network/AtprotoOAuth/pull/61) [`c26844b`](https://github.com/germ-network/AtprotoOAuth/commit/c26844b5679ee4a4c38869256fca306877150e47) Thanks [@germ-mark](https://github.com/germ-mark)! - use patched oauth4swift for base64/base64url confusion

## 0.5.4

### Patch Changes

- [#59](https://github.com/germ-network/AtprotoOAuth/pull/59) [`4f848c9`](https://github.com/germ-network/AtprotoOAuth/commit/4f848c963879c0a615e18139c06d1c666095e8ab) Thanks [@germ-mark](https://github.com/germ-mark)! - adopt upstream changes to HTTP API

## 0.5.3

### Patch Changes

- [#57](https://github.com/germ-network/AtprotoOAuth/pull/57) [`722ce4e`](https://github.com/germ-network/AtprotoOAuth/commit/722ce4eba00b11738d89010442b014fc96f43be5) Thanks [@germ-mark](https://github.com/germ-mark)! - add mockAmosphere handling of public service getProfile

- [#57](https://github.com/germ-network/AtprotoOAuth/pull/57) [`4bab357`](https://github.com/germ-network/AtprotoOAuth/commit/4bab3576be466486c502bcae910bff73f44292a4) Thanks [@germ-mark](https://github.com/germ-mark)! - don't use non-reserved domain in mock atmosphere, separate out various flavors of getProfile

## 0.5.2

### Patch Changes

- [#55](https://github.com/germ-network/AtprotoOAuth/pull/55) [`211e4aa`](https://github.com/germ-network/AtprotoOAuth/commit/211e4aac14520bcda782dbf62322b713e8e5ad23) Thanks [@germ-mark](https://github.com/germ-mark)! - add dependencies to Mocks targets to fix issues when building in an xcodeproj

## 0.5.1

### Patch Changes

- [#51](https://github.com/germ-network/AtprotoOAuth/pull/51) [`4f82073`](https://github.com/germ-network/AtprotoOAuth/commit/4f82073768b7060a96d381a6e7992d208f89cdb7) Thanks [@germ-mark](https://github.com/germ-mark)! - adopt handle verification

## 0.5.0

### Minor Changes

- [#49](https://github.com/germ-network/AtprotoOAuth/pull/49) [`a958f42`](https://github.com/germ-network/AtprotoOAuth/commit/a958f42110cde8c56db88db4caff24a85e4ae69a) Thanks [@germ-mark](https://github.com/germ-mark)! - Adopt test renaming, mock target pattern, and add a Mock Atmosphere

## 0.4.1

### Patch Changes

- [#46](https://github.com/germ-network/AtprotoOAuth/pull/46) [`4e491db`](https://github.com/germ-network/AtprotoOAuth/commit/4e491dbd76c5bf5962c4cb05333bc5d9c2ffa939) Thanks [@germ-mark](https://github.com/germ-mark)! - check for handle with at:// prefix when confirming handle

## 0.4.0

### Minor Changes

- [#44](https://github.com/germ-network/AtprotoOAuth/pull/44) [`e7ec3af`](https://github.com/germ-network/AtprotoOAuth/commit/e7ec3afd3486abde0134faf8ae8d3500302373ca) Thanks [@germ-mark](https://github.com/germ-mark)! - \* adopt refresh changes in oauth4Swift, consuming an optional saved state, changing our refreshed(tokenState:) api to take an optional parameter.
  - expose an api to merge session archive state

## 0.3.0

### Minor Changes

- [#37](https://github.com/germ-network/AtprotoOAuth/pull/37) [`68b0610`](https://github.com/germ-network/AtprotoOAuth/commit/68b061099f94febd8340c584631b6805f4ec3699) Thanks [@anna-germ](https://github.com/anna-germ)! - Get rid of AtprotoOAuthAgent's lazyIssuer
  Make convenience function on Atproto.Resolver that combines getAuthorizationServerURL with initial identity resolution logic

### Patch Changes

- [#41](https://github.com/germ-network/AtprotoOAuth/pull/41) [`80712a6`](https://github.com/germ-network/AtprotoOAuth/commit/80712a6f6d21f80971403628380828914d09db78) Thanks [@germ-mark](https://github.com/germ-mark)! - adopt a Fallback resolver that combines two resolvers in serial

- [#37](https://github.com/germ-network/AtprotoOAuth/pull/37) [`4a45b28`](https://github.com/germ-network/AtprotoOAuth/commit/4a45b2879af2d86edcbe2f6fc914637c11821764) Thanks [@anna-germ](https://github.com/anna-germ)! - Fix implementation of getAuthorizationURL

## 0.2.1

### Patch Changes

- [#39](https://github.com/germ-network/AtprotoOAuth/pull/39) [`fda8080`](https://github.com/germ-network/AtprotoOAuth/commit/fda8080ba4cae5a61fe4af45e1189acb65b82c04) Thanks [@germ-mark](https://github.com/germ-mark)! - adopt atprotoTypes 0.3.0

## 0.2.0

### Minor Changes

- [#34](https://github.com/germ-network/AtprotoOAuth/pull/34) [`d46bfb8`](https://github.com/germ-network/AtprotoOAuth/commit/d46bfb83eacae1acb8c48905a1ad05977c3afe04) Thanks [@germ-mark](https://github.com/germ-mark)! - Contain the .authorize and .restore parameters in a Client struct

## 0.1.1

### Patch Changes

- [#31](https://github.com/germ-network/AtprotoOAuth/pull/31) [`bf6555e`](https://github.com/germ-network/AtprotoOAuth/commit/bf6555e47b815cfc6ccd4361621101e8a14cf956) Thanks [@anna-germ](https://github.com/anna-germ)! - Use new protocols from AtprotoClient

## 0.1.0

### Minor Changes

- [#27](https://github.com/germ-network/AtprotoOAuth/pull/27) [`5bff861`](https://github.com/germ-network/AtprotoOAuth/commit/5bff861814b113fa024292236a271758decc2b6f) Thanks [@germ-mark](https://github.com/germ-mark)! - This implements correct proxying to the Bluesky appview, adopting
  upstream client interface changes

- [#25](https://github.com/germ-network/AtprotoOAuth/pull/25) [`f9cb9e1`](https://github.com/germ-network/AtprotoOAuth/commit/f9cb9e164aff7c6ff957fcf83f69316079fb272e) Thanks [@germ-mark](https://github.com/germ-mark)! - Adopt GermConvenience that uses [swift http types](https://github.com/apple/swift-http-types)

  The atproto client is in the process of rework, so we commented out the current usage of unauthenticated client in the demo

### Patch Changes

- [#24](https://github.com/germ-network/AtprotoOAuth/pull/24) [`9410a77`](https://github.com/germ-network/AtprotoOAuth/commit/9410a77a2e34016b7068bb4bb64d28621d3b8dd9) Thanks [@germ-mark](https://github.com/germ-mark)! - fix SwiftUI modifiers to be conditional for macOS

- [#25](https://github.com/germ-network/AtprotoOAuth/pull/25) [`feb350d`](https://github.com/germ-network/AtprotoOAuth/commit/feb350d5b349d9693076bbbf89871629d1f24ce0) Thanks [@germ-mark](https://github.com/germ-mark)! - Adopt the change in oauth4swift for token validator to return a boolean, though we throw instead of returning false and don't yet handle getting a different did than we started with (we throw in this case)
