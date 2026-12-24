---
"@germ-network/atprotooauth": minor
---

A session's refresh token is now only sent to the authorization server that issued it. Each refresh rediscovers the account's server, and if the account has moved to another issuer the session ends: the save stream yields `nil` and the update stream `.loggedOut`, so the user can sign in again. `authServerMetadata` also throws `OAuthClientError.issuingServerMismatch` in that case.

**Breaking:** `AtprotoOAuthAgent.lazyServerMetadata` is removed. Use `authServerMetadata`.
