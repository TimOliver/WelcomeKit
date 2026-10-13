# iComics example

Open `iComicsExample.xcodeproj`, select the `iComicsExample` scheme, and run on an iPhone or iPad simulator. The project consumes WelcomeKit through the local Swift package at `..` and targets iOS 15. No network connection, account, or external assets are required.

The shared scheme also runs hosted UIKit integration tests from `Tests` and end-to-end tests from `UITests`. Use **Product → Test** in Xcode to run both suites.

`project.yml` is the source for the checked-in project. After changing its targets or build settings, regenerate with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
cd Examples
xcodegen generate
```

The four page definitions are in `Sources/IComicsWelcome.swift`. Format cards, import rows, the icon, and original placeholder covers are native UIKit views created afresh by each page's media factory. Text-bearing media supports Dynamic Type.

`ExampleCoordinator` owns first-run persistence, controller replacement, and a mock sample queue. Samples start unchecked. Get Started queues samples only if selected; Skip discards pending changes. Both outcomes record onboarding as handled. The library's Replay onboarding button creates a fresh flow with unchecked samples, while preserving any mock samples already queued by the host. Adding the `--uitesting` launch argument resets the example's first-run and queue flags at launch.

This is an onboarding integration example, not a comic reader. It does not import, download, or send analytics. Artwork and sample titles are demonstration placeholders with no claimed third-party attribution or file sizes.
