# Lazycord for iPhone and iPad

An iOS 17+ SwiftUI app using Apple's WKWebView, with the LazyVim-inspired palette shared from `../src/theme.css`. Open **Lazycord.xcodeproj** on a Mac, or follow [ios_setup.md](../ios_setup.md) for the documented xtool/Omarchy workflow on a USB-connected iPhone. This target is separate from the Qt desktop application: Qt WebEngine is not an iOS runtime.

The mobile interface uses touch buttons and native sheets. It includes no app-defined keyboard shortcuts, desktop command palette, shortcut labels, global push-to-talk, tray integration, desktop microphone hook or external updater. Normal system text editing and the hosted website's behavior remain Apple's/Discord's responsibility.

The iOS app uses an original Tokyo Night terminal/chat-bubble icon with a green circuit branch to suggest customization. It uses no Discord/Clyde artwork. See [the icon source and regeneration instructions](Branding/README.md).

## Included

- Safe-area-aware iPhone/iPad layout, swipe navigation, back/forward, direct messages and reload.
- A shared editor-inspired palette, adjustable page size and persistent appearance preferences.
- Native saved-channel list with validation, editing, reordering and on-device persistence.
- Channel-link sharing, attachment download sharing and standard WebKit upload selection.
- Account/login popups sharing the same WebKit session, with the current host displayed.
- Camera/microphone usage descriptions and permission prompting for Discord-origin content.
- A clear website-data reset, app-specific channel links and an offline touch-only sample workspace.
- Xcode unit/UI test targets, an opaque 1024px app icon, required-reason manifest and draft review metadata.

Downloaded attachments are temporary and listed for the current session; use Share to save them into Files. Native UI preferences/bookmarks are stored in the app's own UserDefaults. Web login/session data is managed by WebKit's default website data store; preview uses a nonpersistent store. No token-extraction or native account-action API implementation is included.

## Build and test

Use a supported stable Xcode 26+ installation with an iOS 26+ SDK, as required for current App Store uploads. The deployment target is iOS 17. A simulator runtime must be installed to run tests. No Qt, Electron, Node or third-party Swift packages are required for this target.

From the repository root:

```sh
./bin/verify-ios                     # source/resource checks; works on Linux too
./bin/build-ios --simulator          # unsigned simulator compilation, on a Mac
./bin/build-ios --test               # unit tests and touch UI tests, on a Mac
./bin/build-ios --unsigned-archive   # device compilation only; not an App Store build
```

The **iOS app** GitHub Actions workflow builds/tests on a macOS runner without signing credentials. Test screenshots are retained as attachments in its `.xcresult` artifact. An optional manual workflow input compiles an unsigned device archive. No native jobs have run in this workspace because a Mac/Xcode runner is not connected. Linux device builds are a separate, unverified xtool route documented in [ios_setup.md](../ios_setup.md).

The project is included as ordinary Xcode files and requires no project-generation tool. If source membership changes, regenerate it with `./bin/generate-ios-project` (Python standard library only). App assets and configuration files stay in `ios/`; only the existing CSS palette and MIT license are referenced from the parent project. Keep that folder layout when copying or extracting the source archive.

## Prepare an App Store archive

1. Open `ios/Lazycord.xcodeproj` in Xcode and select your Apple Developer team. Choose a bundle ID owned by your team; `app.lazycord.ios` is an editable development default, not proof of ownership or availability.
2. Configure automatic signing/provisioning with your account and test on real iPhone/iPad hardware. Keep signing keys/profiles outside the repository.
3. Set local team configuration by copying `ios/Config/Signing.example.xcconfig` to `Signing.xcconfig`, or use Xcode's signing UI. Do not commit the local file.
4. Archive/export with existing valid signing assets:

```sh
LAZYCORD_DEVELOPMENT_TEAM=YOURTEAMID ./bin/build-ios --archive
```

This produces a signed archive under `build/ios/` and, if export succeeds, an IPA under `dist/ios/`. It does **not** upload or submit it. Alternatively use Xcode Organizer to validate and distribute to TestFlight/App Store Connect once the listing and review information are complete.

## Store readiness and limits

This is source preparation, not an approved or submitted App Store app. [Apple's rules](https://developer.apple.com/app-store/review/guidelines/) require the appropriate browser framework (2.5.6), more than a repackaged website (4.2), and permission for third-party service use (5.2.2). Native conveniences and a custom theme do not guarantee acceptance. Discord authorization has not been established.

Complete the nullable/unreviewed fields in `AppStore/metadata.draft.json` and review `AppStore/ReviewNotes.md`. Supply public support/privacy-policy URLs, accurate service-data privacy labels, age rating, export-compliance answers, signing and actual device screenshots. The privacy manifest declares CA92.1 for app-owned UserDefaults; it makes no unsupported claim that Discord collects no data.

Live Discord authentication, media, attachment handling, provider callbacks, website layout and connectivity remain unverified on iOS. This is a foreground WebKit client; no mobile Discord background-call, push-notification, screen-broadcast or full-parity claim is made.

## Verification in this workspace

Static checks validate Xcode object references, source membership, resources, shortcut exclusion, permissions, scheme/tests and icon format. Swift compilation, signing and device behavior have not been verified here; this workspace has no configured xtool/Swift SDK or accessible phone connection. Xcode tests require the Mac workflow. The desktop Qt test suite remains a separate regression check and does not verify this iOS app.
