# Experimental global push-to-talk

This implementation adds native shortcut handling and a local Web Audio microphone gate. It is not a verified reproduction of Discord's desktop audio engine. Native shortcut dispatch, real microphone processing and Discord transmission still require live tests on each OS.

## Use

1. Leave voice and stop microphone preview first.
2. In Discord, select **Voice Activity** as the input mode.
3. Open Lazycord's command palette and select **Global push-to-talk**.
4. Select **Set up global shortcut**. Windows uses Ctrl+Alt+Space; macOS uses Control+Option+Space; Linux asks the desktop portal to bind a shortcut.
5. Join voice. Hold the registered shortcut to open the microphone gate, and release it to close the gate. Discord's own mute remains authoritative.

The status bar shows PTT: LIVE, PTT: MUTED or PTT: SETUP. If a shortcut cannot be registered, the requested mode remains gated and the dialog reports the error. Use **Retry shortcut setup**, or explicitly turn the mode off to resume normal voice input.

The mode is initially off. Once enabled, that choice persists across application restarts, with the gate closed until shortcut setup succeeds or the mode is explicitly turned off. A reload also begins with the gate closed; the held state is synchronized after loading. Demo mode does not load saved audio settings or register a native shortcut.

## Behavior and boundaries

- Windows registers a global hotkey through RegisterHotKey. The modifier/key state is checked on activation and polled during a hold so release does not depend on a focused application window.
- macOS registers press/release events through Carbon's hotkey API. This implementation has not been compiled or executed on a Mac here.
- Linux uses org.freedesktop.portal.GlobalShortcuts, with session creation, binding and activation/deactivation. Desktop implementations can decline or lack this portal; setup then reports failure.
- Browser capture is returned unchanged while the mode is off. Turning it on during an existing unprocessed microphone capture is refused; leave voice/preview first.
- While enabled, microphone capture is routed through a gain node into a WebRTC-compatible destination stream. The gate changes gain, not Discord's track.enabled mute control. Camera tracks are preserved. Clones retain the same audio gate, and stopping the last output releases its source microphone and AudioContext.
- Discord-origin subframes inherit state. Same-origin BroadcastChannel state delivery also covers first-party descendants behind an inaccessible ancestor; if such a frame already has an unprocessed microphone when activation reaches it, that microphone is stopped instead of being allowed to bypass the gate.
- If audio processing cannot start, capture fails; it does not fall back to returning an ungated microphone while the mode is on.
- This is local audio gating. It does not send REST/Gateway account actions, read account tokens, implement Rich Presence, or reproduce every Discord device/processing setting. The returned audio track in this mode is a Web Audio destination; device compatibility, latency, constraints, processing and Discord UI behavior need live testing.
- Third-party login origins are not modified by the gate script. This is a feature inside a trusted hosted website, not a security boundary against arbitrary JavaScript running in that website.

## Validation

```sh
./bin/test pushToTalkDefaults qmlSyntax
node tests/microphone_gate_tests.cjs
```

The Qt checks cover default inactive state, script configuration and QML compilation. The JavaScript tests use simulated capture/audio objects to exercise pass-through, late-activation refusal, hold/release transitions, Discord mute preservation, initialization failure, capture cleanup, clones and frame state propagation. They do not test hardware audio or native shortcut dispatch. Node is a development test dependency only; it is not part of the application runtime.

Before calling this feature verified, use a second participant on Windows and both Mac architectures. Check hold/release in another app and a game, modifier release order, shortcut conflicts, permission refusal, reconnect/reload/restart, Discord mute, microphone switching, camera use, screen sharing and stopping the last output. Confirm the second participant hears no microphone audio while the gate is closed. Keep all of these cases pending until evidence is collected.

Primary references: [Windows hotkey registration](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registerhotkey), [Linux global-shortcuts portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html), [Web Audio API](https://www.w3.org/TR/webaudio-1.0/), [same-origin BroadcastChannel delivery](https://html.spec.whatwg.org/multipage/web-messaging.html#broadcasting-to-other-browsing-contexts).
