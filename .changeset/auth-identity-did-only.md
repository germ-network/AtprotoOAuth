---
"@germ-network/atprotooauth": minor
---

**Breaking:** `AuthIdentity.did(_:handle:)` is now `AuthIdentity.did(_:)`. The handle was no longer read; the DID is sent as `login_hint`. Callers drop the `handle:` argument.
