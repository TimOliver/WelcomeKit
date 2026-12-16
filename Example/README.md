# WelcomeKit example

Open `WelcomeKitExample.xcodeproj`, select the `WelcomeKitExample` scheme, and run on an iPhone or iPad simulator. The project consumes the local Swift package at `..`. Xcode resolves BlurUIKit and TORoundedButton on the first build. The sample uses local placeholder artwork and needs no account or network connection at runtime.

The shared scheme also runs hosted UIKit integration tests from `Tests` and end-to-end tests from `UITests`. Use **Product → Test** in Xcode to run both suites.

`project.yml` is the source for the checked-in project and `Info.plist`. After changing its targets, build settings, or scene configuration, regenerate with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
cd Example
xcodegen generate
```

The four page definitions are in `Sources/ExampleWelcome.swift`. Welcome, features, content sources, and optional starter projects demonstrate media, rich body text, captions, and a switch option. The library supplies the grid and list. Custom icon and sample-card views demonstrate `WelcomeMediaView`. The grid and list support Dynamic Type. The illustrated cards use a single VoiceOver description for the whole group. The host window uses `ExampleTheme.accent` as its tint, which WelcomeKit inherits through its default appearance.

Each custom media view lives in its own file under `Sources/Media`, with its supporting views in `Media/Components`. Shared colors and label styling live in `Sources/Helpers`.

The app icon is `Sources/AppIcon.icon`, which opens in Icon Composer. The welcome page shows it with its Liquid Glass finish, as an image exported to the asset catalog. Export it again after changing the icon:

```sh
cd Example
"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" Sources/AppIcon.icon \
  --export-image --output-file Sources/Assets.xcassets/AppIconArtwork.imageset/AppIconArtwork@3x.png \
  --platform iOS --rendition Default --width 200 --height 200 --scale 3
```

The example uses the UIKit scene lifecycle. `SceneDelegate` creates a `UIWindow` attached to its `UIWindowScene` and retains the window's `ExampleCoordinator`. The scene manifest configures one application scene; the app supports a single window.

`ExampleCoordinator` starts onboarding on every app launch and displays its latest outcome. The result screen is an inset grouped table beneath a native navigation controller's large **WelcomeKit** title, with a short description of the library above a **Result** section. Get Started lists a **Completed** status and whether starter projects were **Added** or **Not added**; Skip lists a **Skipped** status. Before any flow finishes, the section shows a placeholder, visible behind the sheet on wide screens. The **Present Again** button creates a fresh flow with the starter-project option off.

The example keeps no persistent state. Artwork and starter projects are original placeholders used to demonstrate page content and option handling.
