# WelcomeKit

A reusable UIKit onboarding library for iOS 15 and later. Supply an ordered array of pages, each with a heading, optional text and media, and any switch options. WelcomeKit presents them and collects temporary choices; your app applies the result.

The library includes a four-page example, Swift Package Manager and CocoaPods integration, and tests for flow state and UIKit behavior. The package declares Swift tools 5.7 and uses Swift 5 language mode. Build with an SDK that includes the iOS 26 UIKit APIs used for glass controls and concentric corners. Older devices use the fallback styles. Both package managers resolve [BlurUIKit](https://github.com/TimOliver/BlurUIKit) for the entrance, backdrop and dismissal effects, and [TORoundedButton](https://github.com/TimOliver/TORoundedButton) for Continue and Get Started.

## Installation

### Swift Package Manager

In Xcode, choose **Add Package Dependencies → Add Local** and select this checkout. Add the `WelcomeKit` product to your app target. For another local package:

```swift
.package(path: "../WelcomeKit")
```

Add `"WelcomeKit"` to the consuming target's dependencies. The package declares iOS 15 as its minimum version.

### CocoaPods

Reference the local checkout from your app's Podfile:

```ruby
platform :ios, '15.0'

target 'YourApp' do
  # Static libraries need a module map for the Objective-C button.
  pod 'TORoundedButton', :modular_headers => true
  pod 'WelcomeKit', :path => '../WelcomeKit'
end
```

Run `pod install` and open the generated workspace. `WelcomeKit.podspec` and `Package.swift` use the same `Sources` tree. Version `0.1.0` is prepared in the podspec; a release tag and public CocoaPods publication are not created by this checkout.

TORoundedButton 2.1.0 declares iOS 12 in its podspec. If Xcode rejects that deployment target, set `IPHONEOS_DEPLOYMENT_TARGET` to `15.0` for the `TORoundedButton` target in your Podfile's `post_install` hook.

## Present a flow

Create page definitions and a fresh controller on the main actor for each presentation:

```swift
import WelcomeKit

extension WelcomeOption.ID {
    static let addSamples: Self = "addSamples"
}

let pages = [
    WelcomePage(id: "welcome", title: "Welcome", body: "Make yourself at home."),
    WelcomePage(id: "preferences", title: "Start with sample content", options: [
        WelcomeOption(id: .addSamples, title: "Add sample content",
                      detail: "It will be added after you tap Get Started.")
    ])
]

let controller = WelcomeViewController(pages: pages)
controller.delegate = self
present(controller, animated: true)
```

Conform to `WelcomeViewControllerDelegate` to receive the outcome. The `delegate` property is weak, so keep the delegate alive for the life of the flow:

```swift
extension HomeViewController: WelcomeViewControllerDelegate {
    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome) {
        switch outcome {
        case .completed(let answers):
            if answers[.addSamples] == true {
                queueSampleContent() // Your app's work.
            }
        case .skipped:
            break // Preserve existing app settings.
        }
        dismiss(animated: true) // Or replace your root/embedded controller.
    }
}
```

Page and option IDs are typed (`WelcomePage.ID` and `WelcomeOption.ID`) and accept string literals. Declare the option IDs as static constants, as above, so the same name is used both to build the pages and to read the answers, and a typo fails to compile.

Page IDs must be unique, and option IDs must be unique across the whole flow. An invalid configuration is a programmer error: the controller stops execution with a message naming the problem rather than throwing. Options may appear on any page, may start on or off, and never require a choice to continue. Returned answers include every configured option, including `false` values. `answers[id]` returns an option's value, or `nil` if the flow didn't include it. `answers.selectedOptions` is the set of options that were on.

### Presenting at launch

During scene connection, call `present(controller, animated: false)` as soon as the root controller is in the visible window. The welcome background and backdrop appear immediately. The first page waits until the controller has appeared and its scene is active. By default, the entrance starts immediately after that.

The [example coordinator](Example/Sources/ExampleCoordinator.swift) passes `entrance: WelcomeEntrance(delay: 0.11)` only at launch to leave time for SpringBoard's crossfade. UIKit doesn't report the exact end of that transition. The delay is in seconds and applies once to the first page and its media. VoiceOver skips the delay.

### Presentation and sizing

WelcomeKit centers a floating sheet at regular widths and fills the screen at compact widths. It adapts as the window resizes or folds. The system form sheet attaches to the bottom edge on some devices, so WelcomeKit uses a custom presentation. The controller ignores other `modalPresentationStyle` values. Keep its `transitioningDelegate` intact.

The sheet fits the tallest page and the controls, within the window's safe area. Its corners follow the inset and radius of the navigation buttons. Pages scroll when they need more height.

- The usual width is `maximumContentWidth` plus page margins, with a minimum size of 540 × 620 points where space permits.
- Portrait windows narrower than 700 points cap the width at 540 points and the height at 80% of available space. Accessibility text sizes lift these caps.
- Windows shorter than 800 points use a sheet up to 736 points wide and fit its height to the content. Media sits beside the text unless accessibility text needs the full width.
- Set `preferredContentSize` before presenting to choose your own size and bypass the automatic sheet proportions.

The background and content zoom and fade together in both layouts. During the full-screen zoom, iOS 26 and later match each corner of the window. Earlier versions approximate the corners using the bottom safe area inset. Once the zoom settles, the background fills the entire window.

The welcome page accepts swipes as soon as its entrance starts. You can tap visible controls while the presentation zoom is still settling.

The app behind the flow zooms in, blurs, and dims until dismissal. As the app comes back into focus, the welcome content and its rounded background blur and fade together. UIKit completes dismissal when the welcome screen fades out, so the app can handle taps and scrolling while its zoom finishes. Get Started reveals the app more slowly, while Skip keeps the usual quick dismissal. With Reduce Motion, the welcome content simply fades out.

### Navigation and completion

Back, Continue, and horizontal swipes preserve selections. Only Get Started completes; scrolling past the final page does nothing. Skip immediately reports `.skipped` without returning pending choices. Each flow reports at most one outcome. The host owns dismissal, persistence, first-run policy, downloads, and imports.

## Content and appearance

`WelcomePage` takes a title, optional body and caption, optional media, and any number of switch options, laid out top to bottom. The title, body, and caption support plain string literals or `.attributed(NSAttributedString)` for selective emphasis, such as coloring your app's name in the title. Break the title with `\n` to choose where its lines fall; in localized titles, leave the breaks to your translators so the lines read naturally in each language. WelcomeKit and the example use manual frame layout throughout. Fonts scale with Dynamic Type; content scrolls vertically when necessary while shared controls stay anchored. A blurred background blurs in behind the page indicator and primary button only while page content flows beneath them, such as in landscape or at large text sizes.

On short screens, such as a phone in landscape, every page rearranges itself automatically: the text and options move to a leading column with the media beside them, and Back, the page indicator, Skip, and the primary button share one compact bar. It normally sits along the bottom edge; when rotation places the camera at the top of a side gutter, the bar follows it and the page flows below. Its blur stays behind that row and appears only when content scrolls beneath it. Pages without media stay in one column, and at accessibility text sizes the page stays stacked so the text keeps the full width. Rotating moves everything into place within the rotation animation. Back and Skip float over the page. Pages that fit below the navigation row keep their balanced vertical position. Only a page that would otherwise scroll tries using the extra space up to the safe area's top, checking the initial media, text, and option frames for overlap with visible navigation buttons. If that space is clear, it moves up just far enough for its last element to meet the footer’s blur boundary, leaving the spare room above the content. If this would place the content above the top of the Back/Skip row or overlap either button, it keeps the normal layout and scrolls. Where navigation sits beside the page instead, a page that would otherwise scroll starts 20 points below the safe area’s top rather than the usual 32, which may let it fit; if it still doesn’t, it scrolls from there.

Use `WelcomeMedia.image(image, accessibilityLabel: "Description")` for an aspect-fit image. For a set of features or sources, use the built-in grid or list, which take `WelcomeMediaItem`s with a title, an optional subtitle, an image or SF Symbol, and an optional tint:

```swift
let features = WelcomeMedia.grid([
    WelcomeMediaItem(title: "Organize", subtitle: "Find your focus", systemImage: "square.grid.2x2"),
    WelcomeMediaItem(title: "Create", subtitle: "Try a fresh idea", systemImage: "pencil.and.outline"),
    WelcomeMediaItem(title: "Explore", subtitle: "Discover more", systemImage: "safari"),
    WelcomeMediaItem(title: "Share", subtitle: "Make it a team effort", systemImage: "person.2")
], columns: 2)

let sources = WelcomeMedia.list([
    WelcomeMediaItem(title: "Files", subtitle: "iCloud Drive and your file providers",
                     systemImage: "folder.fill", tintColor: .systemBlue),
    WelcomeMediaItem(title: "Photos", subtitle: "Images that capture your ideas",
                     systemImage: "photo.fill", tintColor: .systemIndigo),
    WelcomeMediaItem(title: "Videos", subtitle: "Clips from your camera roll",
                     systemImage: "video.fill", tintColor: .systemGreen)
])
```

Both draw their cards on the appearance's `secondaryBackgroundColor`, with titles in `titleColor` and subtitles in `bodyColor`, and read each item to VoiceOver as one element. A grid fills its rows in reading order, leaving a short last row at the leading edge, and draws untinted images in `bodyColor`. A list fills each image's tile with the item's tint, or the flow's tint color, and draws the image in white. Each plays a one-time entrance as its page first arrives: the grid's cards zoom and fade in, spreading from the leading corner in a diagonal wave, and the list's rows grow from their leading edges one after another as their content fades in.

The grid and list are also available as `WelcomeGridView` and `WelcomeListView` for your own content. Each takes `WelcomeCell`s: a content view plus an optional background color and corner radius for the card or row drawn behind it. The grid or list owns that card or row, so it can zoom or grow it as the page arrives and fade the content in over it. The content is any view that sizes itself for a width in `sizeThatFits(_:)` and follows Dynamic Type; it fills the card or row, so it supplies its own padding. `WelcomeGridItemView` and `WelcomeListItemView` are the built-in contents, so you can mix them with your own. Build the grid or list in a factory that receives the flow's appearance, which also styles any other custom media to match:

```swift
let sources = WelcomeMedia(styledBy: { appearance in
    WelcomeListView(cells: [
        WelcomeCell(content: WelcomeListItemView(item: files, appearance: appearance)),
        WelcomeCell(content: SourceRow(photos), backgroundColor: .systemIndigo, cornerRadius: 20)
    ], appearance: appearance)
})
```

`WelcomeMedia.grid(_:columns:)` and `.list(_:)` accept cells too. A cell's background color defaults to the appearance's `secondaryBackgroundColor`, and its corner radius to the grid or list's own.

Each custom cell holds a live view. Sharing one between pages moves that view out of the first page. If you reuse a media configuration, create the cells inside `WelcomeMedia(styledBy:)` as shown above. The built-in `WelcomeMediaItem` overloads already create fresh views for each page.

For other custom media, make a `UIView` subclass conform to `WelcomeMediaView` and pass a factory:

```swift
final class ProgressChartView: UIView, WelcomeMediaView {
    // WelcomeKit's default preferredSize(fitting:placement:) measures this at the available width.
    override func sizeThatFits(_ size: CGSize) -> CGSize { /* ... */ }
    override func layoutSubviews() { /* ... */ }

    func didBecomeActive() { /* Start visible-page work. */ }
    func didResignActive() { /* Stop visible-page work. */ }

    func prepareForEntrance() { /* Hide what the entrance reveals. */ }
    func playEntrance(reducingMotion: Bool) { /* Reveal it, once. */ }
}

let media = WelcomeMedia { ProgressChartView() }
```

`WelcomeMediaView`'s requirements all have default implementations. `preferredSize(fitting:placement:)` sizes the media wherever the page places it, and by default takes the full width at the height of `sizeThatFits(_:)`. Its `placement` is `.aboveText`, where the height is unlimited, or `.besideText` on short screens, where it receives the column's width and the height available without scrolling. Above the text, return a narrower width to sit at the leading edge aligned with the text, which can leave room for the page to use the row Back and Skip float over. Beside the text, return a narrower width to sit centered in the column, or a size that fits the height to avoid scrolling; built-in image media scales to fit both.

`contentIntersects(_:)` defaults to the whole view. Override it when the media has empty margins, or separate or irregular shapes. WelcomeKit passes each navigation button's rectangle in the media's local coordinates after layout. Return `true` only when it overlaps artwork, controls, or decoration that needs clearance. The example's `SampleCardsView` checks the rotated cards individually, allowing Back to sit beside their empty corners. These queries use resting geometry and are independent of touch handling; animated artwork should reserve the area it will occupy throughout its animation.

`didBecomeActive()` and `didResignActive()` do nothing by default. WelcomeKit assigns the media view's frame using the measured height. Custom media should provide its own accessible text and respond to Dynamic Type.

Media can also play its own one-time entrance, which is optional; by default media appears as it is. WelcomeKit calls `prepareForEntrance()` as soon as it creates the view, so it can hide its content before the page is swiped into view, and `playEntrance(reducingMotion:)` as the page first arrives, once per presentation of the flow. While the user drags, the entrance starts once 60% of the page is on screen, even if they then let it slide back. After a released swipe, or Continue or Back, it starts about 80% of the way through the page's travel, so the media comes alive as the page lands rather than after it stops. A page that arrives without moving, such as with Reduce Motion, starts it as the page settles. Returning to the page later shows the media as it was left. On the first page, the media's entrance starts along with the flow's own. Change only alpha and transforms while preparing, so the media measures the same throughout, and keep `contentIntersects(_:)` answering for the resting layout. When `reducingMotion` is `true`, reveal the content without movement. While VoiceOver is running, WelcomeKit skips both calls. The example's `SampleCardsView` tucks its rear cards upright behind the front card, then fans them out to their tilt one after the other.

The factory runs once per page for each presentation of the flow. The same view is shown whenever its page is on screen, so media and option rows keep their state as the user pages back and forth. Activation means the page has settled while the controller is visible, not merely that it was created or partly revealed. The entrance animation runs once per flow on the first page. Each element of the page — the media, every line of the title, the body, caption, and options — fades in and sharpens from its own blur while rising into place, one after another. The fade and blur clear at an even pace together, and the rise is a spring that settles a little after them, so each element is still drifting into place as it becomes legible. Skip starts fading in slightly before the page indicator and primary button. `WelcomeEntrance.delay` counts seconds from the start of an animated presentation. The default is zero, so the page starts appearing with the sheet. The example’s **Present Again** action uses `WelcomeEntrance(delay: 0.45)` to reveal the first page as the zoom settles. If the delay outlasts the presentation, the page waits only for the remaining time. Reduce Motion replaces the movement and blur with a short fade, and the animation is skipped while VoiceOver is running. Tune it with `WelcomeEntrance`, or pass `entrance: nil` to turn it off:

```swift
let controller = WelcomeViewController(
    pages: pages,
    entrance: WelcomeEntrance(duration: 1.2, stagger: 0.15, travel: 24)
)
```

`WelcomeAppearance` provides colors, base fonts, and maximum content width. Its `tintColor` defaults to `nil`, so the primary button and option switches inherit the host view or window's tint and follow changes to it. Set `appearance.tintColor` to supply an explicit accent color. Back and Skip use the system label color instead, and the active progress dot uses `titleColor`. Progress dots are display-only. The library does not contain a logging policy, consent subsystem, or download UI.

WelcomeKit supplies Back and Skip, so a host navigation controller is optional. Back shows a chevron. Skip shows its title unless it sits in a side gutter or the compact bar lacks enough room beside the page indicator. In those cases it shows a forward double chevron and keeps its localized title for VoiceOver and the Large Content Viewer. Both buttons use Liquid Glass on iOS 26 and later and blurred capsules on earlier versions. Back fades in as you leave the first page and Skip fades out as you reach the last, both following the pages' scroll position. Like bar items, their titles keep a fixed size and appear enlarged in the Large Content Viewer at accessibility text sizes. They mirror in right-to-left languages, and their titles use WelcomeKit's localized defaults or your `WelcomeStrings` overrides.

## Localization

`WelcomeStrings()` loads bundled translations for **Back**, **Skip**, **Continue**, and **Get Started**. The initial languages are English, Japanese, French, German, Spanish, Italian, Brazilian Portuguese, Korean, Simplified Chinese, and Traditional Chinese. English is the development language and fallback.

Override any title independently; omitted titles keep their localized defaults. Explicit values, including empty strings, are used exactly as supplied:

```swift
let strings = WelcomeStrings(
    getStarted: NSLocalizedString("Start Exploring", comment: "Finish onboarding and begin using the app")
)

let controller = WelcomeViewController(pages: pages, strings: strings)
controller.delegate = self
```

The translations live in `Sources/Resources/<language>.lproj/WelcomeKit.strings`. Swift Package Manager loads them through `Bundle.module`; CocoaPods embeds `WelcomeKitResources.bundle` for static and framework integrations. Both use the same files and require no additional resource setup in the consuming target.

Language selection follows Foundation's normal bundle behavior and your app's supported languages. Add the languages your app supports in its localization settings. If you intentionally want library controls translated into languages that the rest of your app does not support, opt into `CFBundleAllowMixedLocalizations` in the app's Info.plist. WelcomeKit does not change that app-wide policy. See Apple's [package localization guidance](https://developer.apple.com/documentation/xcode/localizing-package-resources) and [bundle localization settings](https://developer.apple.com/documentation/bundleresources/bundle-configuration).

These bundled translations cover the four navigation titles. The host still supplies localized page content, option text, and any custom media descriptions.

## Run the example

Open `Example/WelcomeKitExample.xcodeproj`, choose **WelcomeKitExample**, and run on an iPhone or iPad simulator. The project consumes the local Swift package. Its four pages introduce a sample app, present features and content sources, and offer optional starter projects using native media views. The host window supplies the accent color, which WelcomeKit inherits through its default appearance.

After onboarding, the **Status** row shows **Completed** or **Skipped**. Under **Results**, the **Starter projects** row shows **Added**, **Not added**, or **No selection** if the user skipped. **Present Again** creates a fresh flow with the switch off. Every launch begins with onboarding. The example keeps no persistent state and uses placeholder artwork and projects.

The Xcode project is checked in. If you change its definition, regenerate it with `xcodegen generate --spec Example/project.yml`.

## Internal structure

The public API lives directly under `Sources`. Start in `WelcomeViewController` to trace a user action from a tap or swipe to the final outcome. The controller also decides when a page becomes active. Follow these paths under `Sources/Internal` for changes to specific behavior.

- **Flow and navigation** — `WelcomeFlowState` validates identifiers, retains selections and accepts one outcome. `WelcomePageTransition` distinguishes a swipe from a redirectable button transition. `Views/WelcomePagingView` positions pages in reading order and schedules media reveals alongside the paging spring.
- **Sheet sizing** — `Layout/WelcomeSheetLayout` chooses the arrangement and margins for both fitting and display. Its inputs double as the measurement key. Changing fonts or button titles also invalidates the controller's saved measurement.
- **Controls** — `Layout/WelcomeControlsLayout+Inputs` reads UIKit geometry and control sizes. `Layout/WelcomeControlsLayout` turns those measurements into frames, clearances and navigation obstacles. `Views/WelcomeControlsView` applies the frames and passes touches through empty space.
- **Page layout** — `Views/WelcomePageContentView` handles scrolling, vertical balance, collision avoidance and activation. `Views/WelcomePageComposition` measures the media and text together and positions them inside that scrollable area. Sheet fitting uses the same calculation without moving the views.
- **Text and options** — `Views/WelcomeTitleView` keeps one label per title line for the entrance. `Views/WelcomeLabelPair` shares wrapping and spacing between cards, rows and switches. The parent view supplies the VoiceOver label.
- **Animations** — `Animation/WelcomePageEntranceAnimator` prepares and restores the first page. The three files under `Presentation` handle the modal transition, its backdrop and the choice of animation timing. Keep the presenting controller's model geometry stable during the zoom so navigation bars can restore their large titles after rotation.

The layout helpers accept geometry directly, so tests can cover camera corners, vertical gutters, right-to-left controls, and older screen shapes without requiring a specific simulator orientation. Layout remains frame-based throughout.

## Validation

Run the package's tests against an installed iOS simulator, for example:

```sh
xcodebuild -scheme WelcomeKit \
  -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' test

xcodebuild -project Example/WelcomeKitExample.xcodeproj \
  -scheme WelcomeKitExample \
  -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' test

pod lib lint WelcomeKit.podspec --allow-warnings --test-specs=Localization

# Check CocoaPods static library integration as well.
pod lib lint WelcomeKit.podspec --allow-warnings --test-specs=Localization --use-libraries --use-modular-headers
```

Use an available simulator name on your machine. The package scheme runs flow-state and localization tests. The CocoaPods `Localization` test spec uses the same localization tests to check its built resource bundle. The example scheme runs UIKit tests hosted in the app and end-to-end UI tests, including large text and rotation. UIKit control dispatch requires an app host, so those tests live in `Example/Tests` rather than the package's hostless test target.

UIKit coverage includes safe-area resizing, both camera corners, vertical gutters, long button titles at accessibility text sizes, right-to-left navigation and options, inherited and explicit tints, dynamic-color updates, media lifecycle and sizing, interrupted swipes, and presentation and dismissal animations. Geometry tests exercise unusual screen shapes independently of the current device orientation.

Separate consumer apps on iOS 27.1 also verified French and Japanese defaults and partial overrides through SPM, CocoaPods dynamic frameworks, and CocoaPods static libraries. An unsupported Dutch preference fell back to English.

The package is UIKit-based, so `swift test` on a macOS destination is not an iOS test run. iOS 15 is the deployment target; an iOS 15 runtime or device was not available for this validation.

## License

MIT. See [LICENSE](LICENSE).
