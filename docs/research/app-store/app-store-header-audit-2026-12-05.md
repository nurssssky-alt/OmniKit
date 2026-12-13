# App Store header audit (2026-12-05)

## Finding

The current failure is not one single broken download. The App Store request rewrite is disabled on the device while we isolate the earlier response-decoding failure. In the newest archived attempt, `appstored` rejected a Claude purchase with `AMSErrorDomain` code 305; the purchase-task record says the content requires iOS 18.0 or later and reports HTTP 200. A separate AppStore network task also completed TLS and HTTP 200, but the logs do not establish that it was the same request. No asset transfer or installer activity followed in the captured purchase flow. With the Store toggle off, this attempt was not a test of the 18.3 rewrite.

The previous Gemini observation is a different stage: the product card said `Open`, the account's App Updates list was empty, and no Gemini update request or IPA was observed. That means no Gemini update was offered to the device in the captured flow. The installer bypass cannot change that: it only runs later, after an app package reaches MobileInstallation.

## Request-stage evidence

| Flow | Evidence | What it establishes |
| --- | --- | --- |
| Gemini product card / updates feed | User saw `Open`; account App Updates was empty. Three generic `appstored:Updates` events contained no Gemini ID/name. The earlier 120-second trace did not identify a catalog/feed endpoint. | No offered Gemini update was observed. The exact endpoint and OS fields used by that feed remain unknown. |
| Historical `buyProduct` purchase validation | In the earlier narrow-hook build, the observed User-Agent contained `iOS/18.0.0`. No `osVersion`/`mtOsVersion` query or header was observed. The same trace saw unrelated Apple telemetry at `iOS/16.7.16`. | A User-Agent rewrite worked on that one purchase endpoint. It did not prove the device OS metadata or catalog/feed request was rewritten. |
| Historical IPA asset request | An `iosapps.itunes.apple.com/itunes-assets/...ipa` request carried User-Agent `iOS/16.7.16` in the earlier narrow-hook build. The device logs separately record two completed Claude transfers of 170,399,744 bytes, followed by local `installd` minimum-OS code 9 rejection. | The old endpoint scope did not rewrite the asset request. Those attempts did receive the IPA; installation then failed. This is separate from the current attempt. |
| New Claude purchase attempt, Store toggle off | At 20:31:45 the App Store logged an offer-button action for Claude, and `appstored` began a purchase transaction. At 20:31:47–20:31:48, `appstored` recorded purchase error 305 / “Server canceled the purchase”; the server's user-facing explanation required iOS 18.0+ and its response status was 200. The capture has no matching `installd` or `installcoordinationd` events. There were zero OmniKit rewrite log messages for `appstored`, `AppStore`, or `ProductPageExtension` in this archive. | The purchase was cancelled before an IPA request. Because the Store toggle was off, this is expected behavior and says nothing about whether an enabled 18.3 rewrite would pass. The absence of rewrite log lines does not independently prove the dylib was loaded in each process. |
| App Store connection error | With the broad 18.3 rewrite enabled, an earlier trace showed TCP/TLS success, HTTP 304, then JetEngine `MissingEncryptionKey identifier=3`. | This is an application response-decoding failure, not a transport failure. A version/capability response mismatch is plausible, but the trace does not prove that the spoof caused it. No matching decode error appeared in the newer archive. |

## What the current source can change

`Tweaks/InstallFixes/AppStore/StoreVersion.xm` is injected into `appstored`, `AppStore`, and `ProductPageExtension`. If the shared Store state is enabled, it mutates `NSMutableURLRequest` objects only when the URL is HTTPS and its host is `apple.com` or a subdomain. It has no endpoint allowlist, so the change applies to every matching Apple request built through those hooked methods, including unrelated Apple requests from those processes.

The value currently compiled into the source is `18.3.0`. The hooks can change:

- `User-Agent` strings containing `iOS/`, `iPadOS/`, `iOS `, `CPU OS `, or `OS/` version patterns; the same version pattern is also searched in every other string-valued header, so this is not limited to headers named `client-info`.
- Header, URL-query, form-body, and recursively nested JSON string fields whose normalized names exactly match `osVersion` or `mtOsVersion`. The code replaces the entire value with `18.3.0`.
- JSON bodies up to 2 MiB and UTF-8 form bodies. It does not handle streamed bodies, binary/protobuf bodies, larger bodies, or version fields represented as non-string JSON values.

It does not intentionally rewrite `mtOsBuildNumber`, device model, hardware identifiers, `Accept`, `Accept-Language`, `Content-Type`, cookies, authorization, store-front, or other values unless a string happens to contain one of the matched version patterns. The URL and request body can still be changed even when those headers are untouched.

The previously installed build used a suffix rule that could also match `minimumOSVersion`, `requiredOSVersion`, `supportedOSVersion`, or `minOSVersion`. The source has now been narrowed to exact normalized `osVersion` and `mtOsVersion` names; this change has not been deployed or verified on the device.

The filter omits other possible Store-related processes, including `itunesstored`; whether that process handles any relevant request on this device is not yet established. The hook also does not sit at the CFNetwork wire boundary, so traffic built through another request path may bypass it. A source-level capability is not proof of an outgoing header.

## Why the existing observer cannot answer “all headers”

`tools/research/app-store-observation/observe_store_os_metadata.py` records only host/path, `osVersion`/`mtOsVersion` query/header values, and the iOS version extracted from User-Agent. It deliberately omits every other header value and request body. Its `NSMutableURLRequest.setValue:` observer now obtains the URL from the request object instead of using a shared last-request variable; the change has not yet been verified on device. The later `NSURLSession` task hooks bind their selected fields to a request object, but still do not record the complete header set.

The tweak's own `os_log` messages only say that some OS-version header/query/body field changed. They omit the field name, old/new value, request host/path, process role, and transaction identity. The messages therefore cannot correlate a rewrite to search, update-feed, purchase, or asset traffic.

## Correct next measurement

Keep the Store rewrite disabled while fixing the current Vesper Frida transport error. Then observe, without modifying, each real flow separately: App Store search/product refresh, the App Updates feed, purchase validation, and the IPA asset request. At the URLSession task boundary, record the process, redacted host/path, all header **names**, and only non-secret version/capability values needed for this audit. Redact authorization, cookies, account identifiers, signed URLs, and opaque tokens. Bind records to each request object rather than a global last-request variable.

Only after the catalog/feed and purchase endpoints are identified should the rewrite be narrowed and enabled for a controlled retry. Verify separately that the feed offers the intended version, Apple accepts the purchase, an asset is transferred, the installer accepts the package, and the existing app data remains intact. Do not treat the current Claude code-305 result as an installer test or the earlier Claude IPA transfer as proof that Gemini was offered.

Current setting: `appStoreUnlockEnabled=false`; `minimumOSInstallBypassEnabled=true`. The App Store was launched after a locally approved Vesper restart (PID 15154), but Vesper's Frida script creation failed, so no UI screenshot or live request-header capture was obtained in this pass. A separate AppStore network task at 20:33:18 completed TLS and HTTP 200 (5,693 request bytes, 527 response bytes); the logs do not establish that it was the Claude purchase request. The installed Gemini and its data remain untouched.

## Follow-up passive capture

After restoring the SSH tunnel and running Vesper from the checked-out source, Vesper successfully selected the Search tab. During a separate 30-second passive `appstored` observation with the Store rewrite disabled, a `bag.itunes.apple.com/bag.xml` task contained `osVersion=16.7.16` in its query and `iOS/16.7.16` in User-Agent. A `buyProduct` task also had `iOS/16.7.16` in User-Agent; selected OS-version headers and query fields were absent in that task. These requests occurred in the observation window, but their causal relationship to the tab selection and to Gemini was not established. This observer does not capture all headers or request bodies. The Gemini update-feed endpoint remains unidentified.

The installed Vesper Python package had an older 184,603-byte agent that failed at Frida script creation; the 100,960-byte checked-out source agent loaded and Vesper UI capture succeeded when run with the source directory on `PYTHONPATH`. The installed package itself was not replaced.

## Package 22 isolation (2026-12-05)

The App Store displayed its connection error while package 21 was active. A device log around 21:33:32 recorded JetEngine failing to parse an encrypted JetPack segment with `MissingEncryptionKey identifier=32780`, then showing the error page. This establishes the client decoding failure, not which request field caused it. Package 22 removes the `bag.xml` rewrite while retaining User-Agent rewriting for the observed `buyProduct` endpoint. A synthetic NSMutableURLRequest constructed inside the restarted `appstored` process, without a network send, returned User-Agent `iOS/18.3.0` for the purchase endpoint and `iOS/16.7.16` for `bag.xml`. The store and installer switches remain enabled. The existing AppStore process predates package 22; an exact-scope Vesper restart approval is pending, so store recovery and actual network behavior remain unverified.
