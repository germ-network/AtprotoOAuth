---
"@germ-network/atprotooauth": minor
---

Require oauth4swift 0.10 and discover through `OAuth.discoverProtectedResource` and `OAuth.discoverAuthorizationServer` (germ-network/oauth4swift#87). The PDS endpoint from the DID document is normalized to its origin before discovery, as Bluesky's resolver does, so a trailing slash, path, uppercase host or default port no longer matters; the metadata's `resource` and `issuer` must then match that origin exactly. An endpoint carrying userinfo is refused.
