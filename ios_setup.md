# Test Lazycord on an iPhone from Omarchy

This guide uses **xtool** (the command is singular) and the community **omarchy-apple-dev** toolkit to build the SwiftUI/WKWebView app on Linux and install it on a USB-connected iPhone. A Mac is not required for this device workflow. The existing `bin/build-ios` script uses Xcode and remains a separate Mac-only workflow.

Instructions were checked against upstream documentation on **2026-11-02**. This workspace has not built or deployed Lazycord with xtool: Swift/xtool are not installed here, and the agent cannot access the phone connection. Treat the steps below as a documented setup path awaiting a real build and device run. See the [upstream xtool project](https://github.com/xtool-org/xtool) for its Linux build/sign/install support.

## 1. Install the toolchain

You need an iPhone running **iOS 17 or later**, a USB data cable, an Apple account, internet access, and disk space for the toolchain and Apple SDK archive. Keep the complete Lazycord checkout: its iOS project also references `src/theme.css` and `LICENSE`.

Use the toolkit's **full** SDK mode for this app. Its experimental no-Xcode-download mode supports only a limited SwiftUI/framework subset; Lazycord also needs WebKit and UIKit. In full mode, you download Apple's Xcode archive to extract SDK components on Linux; you do not run Xcode. Follow the version pairing printed by the installer rather than choosing an arbitrary SDK. [Toolkit requirements and installation](https://github.com/joshuaswarren/omarchy-apple-dev#readme)

Run these commands in your own interactive terminal. They install tools and may request your sudo password. If you already have the toolkit, reuse its checkout instead of cloning over it.

```bash
mkdir -p "$HOME/Work"
git clone https://github.com/joshuaswarren/omarchy-apple-dev.git "$HOME/Work/omarchy-apple-dev"
export APPLE_DEV_TOOLS="$HOME/Work/omarchy-apple-dev"
cd "$APPLE_DEV_TOOLS"
./install-toolchain.sh --mode full
```

At the SDK prompt, download the matching `.xip` through [Apple's downloads page](https://developer.apple.com/download/all/?q=Xcode), sign in, and accept the applicable agreement. Then rerun with the actual downloaded filename:

```bash
XCODE_XIP="$HOME/Downloads/Xcode_27.0.xip" ./install-toolchain.sh --mode full
```

The filename above is an example; use the version your installer requests. Open a fresh terminal if needed, then verify:

```bash
export APPLE_DEV_TOOLS="$HOME/Work/omarchy-apple-dev"
swift --version
xtool --help
swift sdk list
```

The SDK list should include `darwin`. The toolkit manages its patched xtool and SDK together; avoid replacing just one component with an unrelated release. Installation details: [Omarchy toolkit getting-started guide](https://github.com/joshuaswarren/omarchy-apple-dev/blob/main/GETTING-STARTED.md).

## 2. Authenticate and connect the iPhone

Authenticate interactively:

```bash
xtool auth
```

Upstream supports a paid developer account's App Store Connect API key or Apple-account password authentication. The latter uses private Apple authentication APIs; choose the mode appropriate to your account and enter credentials in the tool's prompt. Keep keys and credentials outside this repository. [xtool authentication/setup guidance](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md)

Connect the unlocked iPhone directly by USB. Accept **Trust This Computer** on the phone and enter its passcode. Check visibility and pairing:

```bash
idevice_id -l
idevicepair pair
idevicepair validate
xtool devices
```

These `idevice*` commands come from libimobiledevice, which the toolkit requires. With several devices connected, disconnect the others for these examples. `idevice_id -l` should print a device identifier; pairing validation should succeed. [libimobiledevice tools](https://github.com/libimobiledevice/libimobiledevice)

If requested, enable **Settings → Privacy & Security → Developer Mode**, restart the phone, and confirm after unlocking. If the option is initially absent, attempt installation first and check again. After the first install, iOS may also require **Settings → General → VPN & Device Management → your developer identity → Trust**. Retry installation after accepting prompts. [xtool's device tutorial](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/First-app.tutorial), [Apple Developer Mode instructions](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).

## 3. Generate an adapter for this app

Lazycord currently ships an Xcode project, while xtool builds SwiftPM projects. Generate the toolkit's adapter for the **Lazycord** application target. Replace `com.yourname.lazycord` with a unique identifier for your account. Keep the same identifier on later installs to preserve the test app's identity.

```bash
cd "$HOME/Work/lazycord"
./bin/verify-ios
python3 "$APPLE_DEV_TOOLS/tools/xcodeproj2xtool.py" \
  ios/Lazycord.xcodeproj \
  --target Lazycord \
  --out "$PWD/build/ios/xtool-adapter" \
  --bundle-id com.yourname.lazycord
cd build/ios/xtool-adapter
```

The adapter contains `Package.swift`, `xtool.yml`, resolved app metadata and links to the original sources/resources. It lives under the ignored `build/` directory. Read conversion warnings before continuing: missing application sources, permissions or resources need fixing. This selects the app; it does not run the Xcode unit/UI test targets. Regenerate after changing project membership or build settings, and keep the original checkout in place. [Converter implementation and supported options](https://github.com/joshuaswarren/omarchy-apple-dev/blob/main/tools/xcodeproj2xtool.py)

## 4. Build and preserve the bundled resources

From the adapter directory:

```bash
ulimit -n 65536
CONFIGURATION=debug "$APPLE_DEV_TOOLS/ship.sh" --device
```

Despite its name, `ship.sh --device` builds a device app, prepares its icon and places resources at the app bundle root. It does **not** upload, submit, or distribution-sign the app. The next install command handles development signing. This resource step matters because Lazycord looks up `theme.css` and `Preview.html` through `Bundle.main`; a plain SwiftPM build may leave them only in a nested resource bundle. [Device packaging implementation](https://github.com/joshuaswarren/omarchy-apple-dev/blob/main/ship.sh)

Confirm the expected files before installation:

```bash
python3 - <<'PY'
from pathlib import Path
import plistlib

app = Path('xtool/Lazycord.app')
for name in ['Lazycord', 'Info.plist', 'theme.css', 'Preview.html', 'PrivacyInfo.xcprivacy']:
    assert (app / name).is_file(), f'Missing app resource: {name}'
with (app / 'Info.plist').open('rb') as source:
    info = plistlib.load(source)
for key in ['NSCameraUsageDescription', 'NSMicrophoneUsageDescription']:
    assert info.get(key), f'Missing permission description: {key}'
assert float(info['MinimumOSVersion']) >= 17, 'Wrong deployment target'
print('Bundle files present:', app.resolve())
print('Bundle ID:', info['CFBundleIdentifier'])
PY
```

This checks packaging only. A successful build or resource check does not prove sign-in, calls or other Discord features work.

## 5. Install and test

Keep the phone unlocked and run:

```bash
xtool install xtool/Lazycord.app
```

xtool handles development provisioning/signing and installation. Accept any remaining phone/account prompts, retry if asked, and launch **Lazycord** from the iPhone's Home Screen. This is a development install, not an App Store release. [Toolkit device-install workflow](https://github.com/joshuaswarren/omarchy-apple-dev/blob/main/GETTING-STARTED.md)

Test these app-specific behaviors on the phone:

- Open **More → Preview sample workspace**. Change sample channels and send a sample message; it should remain offline. Close it with **Done**.
- Open **Appearance**. Toggle the theme and adjust page size. Relaunch and check that settings persist.
- Use the bottom touch controls. Check portrait/landscape layout, safe areas, typing, keyboard dismissal and swipe navigation. There should be no app shortcut menu, command palette or shortcut labels. Normal iOS editing and Discord's own website keyboard behavior remain available.
- Sign in through the hosted Discord page and verify a real channel loads. Check back/forward, reload, direct messages, login persistence and any provider popup you use.
- Save a channel, relaunch, reopen it, reorder/delete it and share its link.
- Upload a small attachment. Download an attachment into the app's Downloads list and use Share to save it to Files; test external links too.
- Test microphone/camera permission prompts and a foreground call with another participant. Record what actually works; background calls, push notifications and screen broadcast are not implemented as native features.
- Use **Clear website data**, verify the client signs out, and check that Back cannot restore the previous signed-in page. Appearance preferences and saved channels are separate from website data.

Record the phone model, iOS version, toolchain versions, build errors and test results. Live Discord functionality remains unverified until these checks are performed.

## 6. Iterate and troubleshoot

After editing Swift or the shared CSS, repeat the build/resource-check/install steps from the adapter directory. Keep the same bundle ID. Avoid using plain `xtool dev run` as a replacement for this sequence: a rebuild can replace the app bundle that the resource step prepared.

For optional debugging of the installed debug build, run this from the adapter directory:

```bash
"$APPLE_DEV_TOOLS/device-run.sh" --attach
```

This uses the existing build for an LLDB session rather than rebuilding it. Initial debugger setup may download developer-image/runtime support. [Device runner and attach mode](https://github.com/joshuaswarren/omarchy-apple-dev/blob/main/device-run.sh)

| Symptom | Next step |
| --- | --- |
| `xtool`/`swift` not found | Open a new terminal; check the toolchain install completed and its executable directory is on `PATH`. |
| No `darwin` SDK or SDK stamp/version mismatch | Follow the installer's matching-SDK instructions; after changing Swift, use its documented `--repair` path. |
| No device, pairing failure or mux error | Unlock, reconnect with a data cable, accept Trust, then rerun pairing and `xtool devices`. Check `systemctl status usbmuxd.service` in your terminal; installation alone does not establish a USB connection. |
| Developer Mode/untrusted identity error | Complete the phone-side steps above, then retry. |
| Provisioning or bundle-ID error | Check `xtool auth`, your account/team and the unique bundle ID. Follow the reported account/profile limit or expiry instructions. |
| Missing preview or unthemed page | Rerun `ship.sh --device` and the resource check before reinstalling. |
| `Too many open files` | Apply `ulimit -n 65536` in the build terminal; if denied, check your shell's hard limit. |
| Swift compiler error | Keep the exact diagnostic and toolchain versions. The Linux build is not yet validated for this app; compare with the Xcode workflow in `ios/README.md`. |

This route provides physical-device testing on Linux. It does not execute the repository's Xcode/XCTest suite or Apple's iOS Simulator; use `bin/build-ios --test` on the Mac CI/Xcode workflow for those checks. Store signing, privacy disclosures, service authorization and review preparation remain separate; see [the iOS README](ios/README.md).
