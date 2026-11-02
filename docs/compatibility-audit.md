# Discord compatibility and backend audit

Updated 2026-11-01 after adding the experimental global push-to-talk implementation.

**Result: several missing host features are now implemented, but exact parity with the official Discord desktop client is still incomplete and unverified. Live backend communication has not passed verification in this environment.**

Lazycord remains a Qt WebEngine host for Discord's official website, with a native Qt Quick shell. The application now uses `QApplication` and Qt Widgets for native tray/menu integration; Qt Quick still renders its main interface. It contains no independent user-account REST, Gateway, voice, or Rich Presence implementation.

## Changes implemented

| Audit item | Implementation now present | Verification status |
| --- | --- | --- |
| System notifications | Discord's notification requests prompt for permission; `Desktop` presents them through Qt's native tray API. Unsupported systems deny access with a visible reason | Code builds and fallback behavior is tested; real OS notifications and Discord delivery remain unverified |
| Tray/background operation | Native tray menu, show/activate action, close-to-tray while a tray is available, explicit quit confirmation, and window restoration if the tray disappears | Fallback/window behavior tested offscreen; actual tray interaction and background calls require native testing |
| Concurrent downloads | Multiple downloads can proceed together. The Downloads dialog shows progress with pause/resume/cancel controls | QML compiles; live transfers unverified |
| Folder uploads | Folder chooser is routed through the Linux desktop portal or native Qt FolderDialog, rather than rejected immediately | Local/UNC path conversion tested; actual Chromium folder enumeration/upload unverified |
| Account connection popups | Eligible user-initiated login/OAuth popups share the main WebEngine profile. A separate window displays the current origin and denies device permissions | Routing policies and QML compilation tested; actual providers/callbacks unverified |
| Channel deep links | Validated `lazycord://channels/...` links and HTTPS Discord channel links; single-instance forwarding and profile locking | Link parsing tested. Native IPC/activation and OS handler dispatch unverified |
| Release discovery | Validated GitHub owner/repository setting, bounded release request, version comparison, source/URL validation and release-download link | Metadata validation tested; no release channel is configured or published |
| Experimental global push-to-talk | Native shortcut adapters for Windows/macOS/Linux and an opt-in browser microphone gate, with saved mode and failure gating | Linux compilation and state logic tested; actual shortcut dispatch and real audio unverified |
| Backend diagnostics | Display-independent `lazycord check --json` checks Discord's documented public gateway-discovery endpoint | Actual attempt failed at DNS resolution; see `backend-probe-result.json` |
| Request diagnostics | In-memory HTTPS/WSS request counts by origin, available through Connection diagnostics | Interceptor builds; live collection unverified. Counts do not prove successful HTTP/Gateway/media operations |
| Native package verification | Windows/macOS packaging scripts now run the added tests and the offline `interface()` interaction test, in addition to the deployed screenshot check | Workflow/scripts statically checked; native jobs have not run. Manual runs can also execute the public gateway check and preserve its JSON result |

“Implemented” means the code exists and compiles. It does not mean that live Discord functionality or native OS behavior has passed an integration test.

## Backend communication and evidence

The main WebEngine view loads `https://discord.com/app`. Demo mode loads only bundled sample content. The theme script changes CSS and the composer shortcut focuses an input. A second script now supplies an opt-in local microphone gate for experimental push-to-talk. Its default capture path is unchanged until the mode is enabled. Account-level backend operations remain the responsibility of Discord's downloaded JavaScript.

The main navigation policy admits HTTPS on the exact `discord.com` host using its default port. Account popups may navigate to external HTTPS login providers in the same profile, while ordinary external links open in the system browser. No user token is extracted, no authorization header is constructed, and no custom account-action API requests are made by the native shell.

The new `ConnectionProbe` makes one separate unauthenticated request:

```text
GET https://discord.com/api/v10/gateway
```

It requires HTTP 200 and a valid secure gateway URL returned by Discord. It follows no redirects and sends no account cookies or credentials. Even a successful result explicitly reports `authenticated_session_verified: false` and `media_verified: false`. It does not establish a Gateway WebSocket session, send Identify, test a user account, or send messages.

Result of the new connectivity attempt during this continuation (still fails before HTTP):

```json
{
  "ok": false,
  "http_status": 0,
  "error": "Host discord.com not found",
  "scope": "unauthenticated_gateway_discovery",
  "authenticated_session_verified": false,
  "media_verified": false
}
```

This failure happens before an HTTP response. It does not establish that Discord's service is down, and it does not establish a successful client connection. No authenticated traffic capture has been obtained.

The new `Traffic` interceptor records aggregate request attempts by origin only. It does not record URL paths, queries, authorization headers, cookies, or message bodies; counts remain in memory until cleared/exit. It does not modify requests. Origin names can include third-party resource providers. The interceptor is attached after QML profile creation, so it is not guaranteed to include the first navigation request. It receives no HTTP response status or voice/media outcome and cannot certify API correctness.

A no-op diagnostic interceptor is now present; the earlier audit's statement that no interceptor existed is superseded. There is still no native JavaScript bridge, API proxy, certificate-error bypass, account-token handling, or replacement account API client in the application source.

## Remaining incomplete items

| Feature | Current status | What is still needed |
| --- | --- | --- |
| Login/MFA/logout/session recovery | Delegated to Discord's site; unverified | Controlled live account tests and restart/expiry/reconnect tests |
| Channels, DMs, messaging, threads, reactions, search and moderation | Delegated to Discord's site; unverified | Server-side round-trip tests with a second participant and permission checks |
| Voice/video calls and device switching | Browser hooks implemented; unverified | Live two-party media tests, permission retry, reconnection and device tests on each target OS |
| Screen sharing and application/system audio | Source chooser implemented; unverified | Native capture/audio tests, Qt codec capability and Discord media negotiation validation |
| Global push-to-talk | Experimental native shortcut + local microphone gate implemented | Actual OS shortcut dispatch, hardware audio, device compatibility and Discord transmission still need live tests; see `push-to-talk.md`. This is not a verified reproduction of Discord's native engine |
| In-game overlay | Not implemented | A genuine native Windows overlay integration; an ordinary floating web window is not equivalent |
| Running-game detection / local Rich Presence IPC | Not implemented | Process discovery plus an authorized presence/IPC implementation; local game discovery alone would not publish Discord presence |
| Unattended update installation | Not implemented | A configured release repository, published platform artifacts, signing identities and an installation/update strategy. Current release checking opens downloads for manual installation |
| External account/provider callbacks | Shared-profile popup code added; unverified | Real provider and callback testing. The URL-path heuristic may not recognize every provider |
| Windows/macOS behavior and distribution | Build scripts/workflows only | Authenticated GitHub access and native runner executions; signing/notarization for public distribution |

The user has requested full parity; the unfinished game overlay, game detection/Rich Presence, unattended update installation and live verification have not been cancelled or marked complete. No repository/CI authentication or controlled native sessions are available. The unfinished native features are also engineering work still outstanding, not something a successful public endpoint check would supply. The present implementation does not satisfy an exact desktop-client parity claim.

## Platform integration boundaries

The app registers its own `lazycord` scheme on Linux/macOS. Windows portable builds include `register-protocol.ps1`, which users can run beside the executable to register that scheme under their own account. It does not take over the official `discord` scheme. A raw `discord://-/channels/...` argument is normalized before Qt parsing when explicitly passed to the executable, because Qt rejects the `-` hostname. Not every official Discord deep-link type is supported.

Tray notifications depend on Qt and OS support, permissions and notification settings. Qt's generic tray API has no per-message click ID; the current implementation retains only the latest notification callback. History and multi-notification click routing are not equivalent to Discord's native notification implementation.

Desktop approval and backend connectivity are separate matters. Discord's documented OAuth/RPC/voice scopes include approval restrictions and do not by themselves grant a complete third-party replacement for its normal client. Its policy also restricts client appearance/layout modifications. Loading the official website does not establish endorsement or policy compliance.

## Validation performed

```sh
./bin/build
./bin/test navigationPolicy zoomBounds injectedScript qmlEnums localFilePaths \
  qmlSyntax channelLinks authPopups gatewayResponses releaseMetadata desktopFallback pushToTalkDefaults
node tests/microphone_gate_tests.cjs
./build/lazycord check --json
```

- Linux build: succeeded.
- Local Qt tests: **24 passed, 0 failed**, including Qt Test initialization/cleanup. Output is in `audit-test-results.txt`.
- Microphone state tests: **15 passed, 0 failed** using simulated capture/Web Audio objects in Node. Output is in `media-test-results.txt`; these are not native input, hardware audio or Discord integration tests.
- Main and account-popup QML: compiled by the `qmlSyntax` test; `qmllint` found no syntax/missing-property/type issues after fixes.
- Workflow, shell scripts, Python packaging tools and macOS registration plist: checked locally.
- Native connection probe: failed DNS lookup, as recorded above.
- Real renderer/UI interaction remains blocked by the previously observed Chromium startup restriction in this environment. The offline `interface()` test has not passed here; no screenshot is claimed.
- No Windows/macOS native run, live account session, messaging test, two-party call, screen/audio capture test or authenticated traffic capture has passed here.

The Qt tests cover native policy/metadata logic, inactive shortcut state and QML compilation; the JavaScript tests cover simulated microphone-gate transitions. They do not prove the unimplemented or unverified behaviors in the tables above. See `live-verification.md` for the outstanding evidence to collect on actual desktops.

## Primary references

- [Discord OAuth2 scopes and approval restrictions](https://docs.discord.com/developers/topics/oauth2)
- [Discord Gateway / Get Gateway](https://docs.discord.com/developers/events/gateway#get-gateway)
- [Discord browser push-to-talk limitation](https://support.discord.com/hc/en-us/articles/211376518-Voice-Input-Modes-101-Push-to-Talk-Voice-Activated)
- [Discord Game Overlay support](https://support.discord.com/hc/en-us/articles/217659737-Game-Overlay-101)
- [Qt native tray and notification support](https://doc.qt.io/qt-6.11/qsystemtrayicon.html)
- [Qt WebEngine notification lifecycle](https://doc.qt.io/qt-6.11/qwebenginenotification.html)
- [Qt WebEngine features and codecs](https://doc.qt.io/qt-6.11/qtwebengine-features.html)
- [Discord Platform Manipulation Policy](https://discord.com/safety/platform-manipulation-policy-explainer)
