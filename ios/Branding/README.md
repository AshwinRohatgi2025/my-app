# Lazycord iOS identity

**Patched conversation** is an original mark for the iOS client: a terminal prompt inside a speech bubble, extended by a green circuit branch. It suggests a customized chat workspace without using Discord's Clyde/controller silhouette, eyes, wordmark or a recolored Discord logo. The visual indicates a themed, unofficial client; it does not claim to be a modified official Discord binary.

Tokyo Night colors connect the icon to the app: navy `#1a1b26`, cyan `#7dcfff`, blue `#7aa2f7`, violet `#bb9af7` and green `#9ece6a`. The broad outline and prompt are the primary shapes; the circuit node and terminal dots are secondary details.

`AppIcon.svg` is the editable vector master. The installed asset is `../Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`, an opaque RGB 1024 × 1024 PNG with full square corners. Xcode uses the existing AppIcon asset-catalog entry. [Apple's asset-catalog documentation](https://developer.apple.com/documentation/xcode/configuring-your-app-icon) describes supplying a single high-resolution image.

![Lazycord iOS icon preview](AppIcon-preview.png)

To regenerate from the repository root, with librsvg's `rsvg-convert` and ImageMagick's `magick` installed:

```sh
./bin/render-ios-icon
./bin/verify-ios
```

These design tools are optional for normal builds because the rendered PNG is included. This is a vector drawing rendered locally; it contains no downloaded Discord artwork or generated-image dependency. The icon is specific to iOS; the desktop icon remains separate. Changing the logo does not establish service authorization or App Store approval.
