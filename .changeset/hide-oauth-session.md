---
"@germ-network/atprotooauth": minor
---

**Breaking:** `AtprotoOAuthAgent` no longer exposes the OAuth machinery behind it. It is now a final class over an internal actor, and it no longer conforms to oauth4swift's `OAuth.SessionCapabilities`, `OAuth.DPoP.Signing` or `OAuth.ClientAuth.Authenticable`.

- `refresh(debounce:)` is now `async`, so a call from an extension on the agent needs `await`. It is declared in this package, so with `MemberImportVisibility` a file that calls it must import `AtprotoOAuth`.
- `startRefresh`, `authServerMetadata`, `authResponse(for:)`, `authenticate`, `getNonce`, `cacheNonce`, `tokenRefreshOptions`, `tokenEndpointAuthMethod`, `authorizationCodeGrantRequest` and `revocationRequest` are removed from the agent, with no replacement.
- `updateStream` is no longer isolated, so reading it doesn't need `await`.
- `repo` is removed; use `did`. `resolver`, `clientId`, `authFetcher` and `dpopKey` are removed.

`AtprotoOAuthMocks` adds `MockAS.acceptRefresh(for:accessToken:refreshToken:scopes:)` and `MockAS.rejectRefresh()`, so a test can drive a real refresh instead of calling `startRefresh`.

Saved archives are unaffected.
