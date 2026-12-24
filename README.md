<h1 align="center">WelcomeKit</h1>

<div align="center">

[![SwiftPM compatible](https://img.shields.io/badge/SwiftPM-compatible-4BC51D.svg?style=flat)](#swift-package-manager)
[![GitHub license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-iOS%2015%2B-lightgrey.svg?style=flat)](#requirements)

</div>

<div align="center">
<img src="screenshot.webp" width="750" alt="WelcomeKit’s four example pages showing a welcome message, a feature grid, a list, and a switch for adding starter projects." />
</div>

`WelcomeKit` is an open source UIKit library for elegantly and fluidly welcoming users to your app for the first time.

It consists of a modal overlay that advances through a series of customizable pages, letting you explain the goal and features of your app in digestible chunks.

The pages are fully customizable, both with predefined templates and custom content that automatically adapt to all screen sizes and variants on modern iOS.

# Features

* Displays images, grids, lists, and custom UIKit views.
* Animates the welcome title one line at a time.
* Remembers switch settings as you swipe back and forth between pages.
* Fills the screen at compact widths and appears as a floating sheet at regular widths.
* Lets you customize fonts, colors, and button titles.
* Supports Dynamic Type, VoiceOver, Reduce Motion, and right-to-left layouts.
* Includes navigation buttons localized in 10 languages.

# Examples

Here’s a two-page welcome screen for a comic book reader.

```swift
import UIKit
import WelcomeKit

class LibraryViewController: UIViewController, WelcomeViewControllerDelegate {
    func showWelcomeScreen() {
        let tips = WelcomeOption(id: "tips", title: "Show reading tips")
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "welcome", title: "Welcome to My Library"),
            WelcomePage(id: "preferences", title: "Make it your own", options: [tips])
        ])
        controller.delegate = self
        present(controller, animated: true)
    }

    func welcomeViewController(_ controller: WelcomeViewController,
                               didFinishWith outcome: WelcomeOutcome) {
        // Leave the existing setting alone if the user taps Skip.
        if case .completed(let answers) = outcome, let showTips = answers["tips"] {
            UserDefaults.standard.set(showTips, forKey: "showReadingTips")
        }
        controller.dismiss(animated: true)
    }
}
```

Your app dismisses the controller for both **Get Started** and **Skip**. Only **Get Started** returns answers.

Try all four pages pictured above in the [example app](Example/README.md), or see how it [customizes the colors](Example/Sources/ExampleWelcome.swift) with `WelcomeAppearance`.

## Page spacing

WelcomeKit chooses margins for the current presentation. A page can override either margin when its content stacks vertically. The gap between the artwork and the heading normally ranges from 24 to 32 points. Use a smaller lower bound to give the artwork more room on short screens.

```swift
let page = WelcomePage(
    id: "welcome",
    title: "Welcome to My Library",
    media: UIImage(named: "AppIconArtwork").map { .appIcon($0) },
    stackedLayout: .init(horizontalMargin: 28, mediaSpacing: 16...32)
)
```

Omitting `verticalMargin` keeps the adaptive top and bottom spacing. Use `columnLayout` to adjust the margins and gap when the artwork sits beside the text. Back, Skip and the footer keep their own clearances.

When a plain paragraph wraps beside a list, WelcomeKit can move both columns inward by up to 8 points each without changing either width. Set `allowsColumnBalancing` to `false` when creating a `WelcomeListView` to keep the exact gap. Custom media can opt in by returning `true` for the same property. Pages with switches always keep their full gap.

## App icons and card colors

Pass a square image from your asset catalog to `WelcomeMedia.appIcon`. WelcomeKit rounds its corners, adds a soft shadow in Light Mode and uses the flow’s tint for a glow in Dark Mode. Set `glowColor` to give the icon its own color. The icon is decorative by default. Supply an `accessibilityLabel` if the heading doesn’t already describe it.

```swift
let page = WelcomePage(
    id: "welcome",
    title: "Welcome to My Library",
    media: UIImage(named: "AppIconArtwork").map { .appIcon($0) }
)
```

If you change the page background, choose a distinct fill for grid cards, list rows and options in both appearances. For example, UIKit provides a matching pair of grouped colors.

```swift
var appearance = WelcomeAppearance()
appearance.backgroundColor = .systemGroupedBackground
appearance.secondaryBackgroundColor = .secondarySystemGroupedBackground
let controller = WelcomeViewController(pages: [page], appearance: appearance)
```

# Requirements

`WelcomeKit` is written in Swift and supports iOS 15 and above. Build with Xcode 26 or later.

## Swift Package Manager

In Xcode, choose **File → Add Package Dependencies**, enter the following URL, and select the `main` branch.

```
https://github.com/TimOliver/WelcomeKit.git
```

Add the `WelcomeKit` product to your app target. Swift Package Manager also installs [BlurUIKit](https://github.com/TimOliver/BlurUIKit) and [TORoundedButton](https://github.com/TimOliver/TORoundedButton).

# Why build this?

I’ve had a lot of feedback over the years from users who opened iComics to its default landing screen and were confused what the point of the app was. 

Some were assuming it was a comic store, and so the fact the landing screen was empty with zero context wasn’t creating a great user experience.

This library aims to solve that issue by slowly stepping newcomers into how the app works. Since this is a pretty fundamental thing of most apps, I decided it would be worth the investment of making a generic library that would work with any app!

# AI Usage Disclosure

The majority of this code was created with the assistance of Claude Code and ChatGPT Codex.

While the basic look and behavior of this library isn’t too complex, adding a large catalog of extra niceties, such as the templates, per-page animations, and above all iPhone Duo support would have been exceptionally time-consuming.

I have personally reviewed all code in this library and am happy to stand by its use in production software.

That being said, as with all AI-generated software, please do thoroughly test this code yourself, and file an issue if you find any issues!

# Credits

`WelcomeKit` was created by [Tim Oliver](https://github.com/TimOliver) for [iComics](https://icomics.net).

# License

`WelcomeKit` is available under the MIT license. Please see the [LICENSE](LICENSE) file for more information.
