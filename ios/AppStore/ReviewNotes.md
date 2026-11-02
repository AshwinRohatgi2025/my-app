# Draft App Review notes — not submitted

Lazycord is an unofficial client that displays Discord's web application through Apple's WKWebView. It does not claim affiliation with Discord. The publisher must establish permission to use the service and supply supporting authorization if requested. This document is a draft, not evidence that permission or review approval exists.

The app icon is Lazycord's original terminal/chat-bubble and circuit-branch design in the Tokyo Night palette. It does not use Discord's Clyde logo or wordmark, and its customization motif does not claim that the app is an official Discord binary modification. The editable artwork and rendering instructions are in `ios/Branding/`.

Native features include touch navigation, local channel bookmarks, appearance/page-size preferences, channel-link sharing and attachment sharing through the system sheet/Files. These features do not establish that Apple's minimum-functionality requirement has been satisfied; App Review makes that determination.

The iOS target has no app-defined keyboard bindings, desktop runtime, tray, global shortcuts, desktop microphone interception or self-updater. Updates are distributed through the App Store/TestFlight. Normal OS text editing and Discord's own hosted page behavior are supplied by Apple/the website.

The More menu includes an explicitly labeled offline sample workspace. It is made-up content and never sends Discord messages. It is available to every user; it is not a concealed review-only mode. Simulator UI tests launch the same preview using test arguments.

Live login is performed inside Discord's actual web page. The publisher must arrange legitimate review access/instructions if App Review needs an account. Do not put personal passwords, tokens, MFA codes or private keys into this repository. Configure any review credentials through App Store Connect's appropriate review-information fields.

Camera/microphone access is requested by Discord content when needed, subject to native OS permission. No VoIP background mode, PushKit/APNs notification service, ReplayKit broadcast extension or claim of native mobile Discord feature parity is included. Background calling, notifications, media capture, uploads, downloads and provider login flows require real-device testing.

Before submission, the publisher must complete:

- Native compilation, simulator and physical-device tests, with real screenshots for supported device sizes.
- Signing identity, provisioning, an owned unique bundle ID, version/build number and App Store Connect app record.
- Public support/privacy-policy URLs and contact information.
- Review of hosted-service data collection/tracking and accurate App Privacy disclosures. The manifest's UserDefaults reason covers app-owned preferences, not all Discord website data practices.
- Age-rating questionnaire, user-generated-content controls, account-management/deletion access, and any hosted subscription/payment flows under the current review rules.
- Third-party service authorization, branding rights and minimum-functionality review.
- Export-compliance answers based on the actual shipped code and hosted functionality; none are attested here.

Primary requirements checked: [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), particularly 2.5.6, 4.2 and 5.2.2; [current SDK requirements](https://developer.apple.com/news/upcoming-requirements/); [required-reason API declarations](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype).
