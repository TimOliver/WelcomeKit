# WelcomeKit example

Open `WelcomeKitExample.xcodeproj`, select the `WelcomeKitExample` scheme, and run on an iPhone or iPad simulator. The project consumes WelcomeKit through the local Swift package at `..` and targets iOS 15. No network connection, account, or external assets are required.

The shared scheme also runs hosted UIKit integration tests from `Tests` and end-to-end tests from `UITests`. Use **Product → Test** in Xcode to run both suites.

`project.yml` is the source for the checked-in project and `Info.plist`. After changing its targets, build settings, or scene configuration, regenerate with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
cd Example
xcodegen generate
```

The four page definitions are in `Sources/ExampleWelcome.swift`. Welcome, features, content sources, and optional starter projects demonstrate media, rich body text, captions, and a switch option. Feature cards, content-source rows, the icon, and sample cards are native UIKit views that conform to `WelcomeMediaView`; each is created once per flow. Text-bearing media supports Dynamic Type, and all views use manual frame layout. The host window uses `ExampleTheme.accent` as its tint, which WelcomeKit inherits through its default appearance.

Each media view lives in its own file under `Sources/Media`, with its supporting views in `Media/Components`. Shared colors and label styling live in `Sources/Helpers`.

The example uses the UIKit scene lifecycle. `SceneDelegate` creates a `UIWindow` attached to its `UIWindowScene` and retains the window's `ExampleCoordinator`. The scene manifest configures one application scene; the app supports a single window.

`ExampleCoordinator` starts onboarding on every app launch and displays its latest outcome. The result screen is an inset grouped table beneath a native navigation controller's large **WelcomeKit** title, with a short description of the library above a **Result** section. Get Started lists a **Completed** status and whether starter projects were **Added** or **Not added**; Skip lists a **Skipped** status. Before any flow finishes, the section shows a placeholder, visible behind the sheet on wide screens. The **Present Again** button creates a fresh flow with the starter-project option off.

The example keeps no persistent state. Artwork and starter projects are original placeholders used to demonstrate page content and option handling.
