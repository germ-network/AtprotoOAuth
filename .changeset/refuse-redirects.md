---
"@germ-network/atprotooauth": minor
---

OAuth requests no longer go through a fetcher that may follow redirects, which could carry a token or a metadata lookup to a server that was never checked.

**Breaking:** `AtprotoOAuthClient.init` and `AtprotoOAuthUtils.getAuthorizationServerURL` take `any RedirectRefusingHTTPFetcher` instead of `HTTPFetcher`. Pass `ManualRedirectFetcher()` in place of a `URLSession`, including `URLSession.manualRedirect()`. A session's PDS requests use the same fetcher, so if you passed one that follows redirects, a redirect from the PDS now throws instead of being followed.
