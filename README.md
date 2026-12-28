[![Apple](https://github.com/germ-network/AtprotoOAuth/actions/workflows/ci-apple.yml/badge.svg)](https://github.com/germ-network/AtprotoOAuth/actions/workflows/ci-apple.yml)
[![Linux](https://github.com/germ-network/AtprotoOAuth/actions/workflows/ci-linux.yml/badge.svg)](https://github.com/germ-network/AtprotoOAuth/actions/workflows/ci-linux.yml)
[![Android](https://github.com/germ-network/AtprotoOAuth/actions/workflows/ci-android.yml/badge.svg)](https://github.com/germ-network/AtprotoOAuth/actions/workflows/ci-android.yml)

Disclaimer: This code is provided for evaluation and is not ready for broader adoption yet!

# Package Composition

```mermaid
graph TD;
    GC[GermConvenience]-->O[oauth4Swift];
    GC-->AtT[AtprotoTypes];
    AtT-->AtC[AtprotoClient];
    AtC-->AO[AtprotoOAuth];
    O --> AO;
```

AtprotoOAuth package is the composition of several packages which can be used
independently. It is primarily the intersection of an atproto Client and an OAuth
2.1 package.

## [AtprotoClient](https://github.com/germ-network/AtprotoClient)
Defines interfaces for commuincating with atproto services, which accepts injected `AtprotoSession` that can make authenticated requests to OAuth protected resources

## [AtprotoTypes](https://github.com/germ-network/AtprotoTypes)
Defines atproto types, primarily but not exclusively from lexicon.
We intend to codegen the lexicon types

## [oauth4swift](https://github.com/germ-network/oauth4swift)
Paralleling oauth4web, contains low-level components from which a full OAuth
client can be built

## [GermConvenience](https://github.com/germ-network/GermConvenience)
Both branches depend on some shared helpers which we park in a GermConvenience
repository

# AtprotoOAuth
AtprotoOAuthClient is an immutable object (struct) that can spawn stateful
AtprotoOAuthSessions (actors) after initiating a user authentication or restoring
from a serialized archive.

Sessions have a one-way lifetime. They internally refresh tokens (serializing
the refresh request) but once permaenently expired, the app should request a new
session object from the AtprotoOAuthClient.

## Persistence
AtprotoOAuthSessions can be persisted with its Codable Archive, and restored
from that archive. The Archive contains a DPoP private key, and should be
handled with the appropriate security for cryptographic secrets.
It is recommended that the entire archive be stored en bloc to remove the risk
of the components falling out of sync (e.g. one component deleted but the other
lingers), but the archive can be deconstructed if the client wishes
to store the keys separately.

The restore returns an async stream (buffering one element) of the session's
archive, so that a consumer of the stream can save updates. This stream is not
available later.

The session does have an API for a similiar stream for the app's mutable state
(hence, not including the DPoP key) for UI updates


# Demo App
The repository contains a demo app under ./Demos.

# Linting and Practices
The repo has a .editorconfig and .swift-format setup. We use both swift
formatter and linter:
```
swift format . -ri && swift format lint . -r
```

`swift format` doesn't check for a space after `///`, so CI does. This lists
the offending lines:
```
grep -rnE --include='*.swift' '^[[:space:]]*///[^ /]' Sources Tests Demos
```
