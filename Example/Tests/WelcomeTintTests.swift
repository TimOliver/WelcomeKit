import UIKit
import XCTest
@testable import WelcomeKit

/// How the flow inherits or overrides the host's tint.
final class WelcomeTintTests: XCTestCase {

    @MainActor
    func testListTilesFitLargeArtworkWithoutEnlargingSmallImagesOrSymbols() throws {
        func tile(for image: UIImage) throws -> UIImageView {
            let item = WelcomeMediaItem(title: "Artwork", image: image, tintColor: .purple)
            let row = WelcomeListItemView(item: item, appearance: WelcomeAppearance())
            row.frame.size = row.sizeThatFits(CGSize(width: 320, height: 200))
            row.layoutIfNeeded()
            return try XCTUnwrap(row.subviews.compactMap { $0 as? UIImageView }.first)
        }

        let symbol = try XCTUnwrap(UIImage(systemName: "folder.fill"))
        let icon = try tile(for: symbol.withRenderingMode(.alwaysTemplate))
        XCTAssertEqual(icon.contentMode, .center)
        XCTAssertNotNil(icon.preferredSymbolConfiguration)
        XCTAssertEqual(icon.tintColor, .white)
        XCTAssertEqual(icon.backgroundColor, .purple)

        let cases: [(CGSize, UIView.ContentMode)] = [
            (CGSize(width: 16, height: 16), .center),
            (CGSize(width: 160, height: 32), .scaleAspectFit),
            (CGSize(width: 32, height: 160), .scaleAspectFit)
        ]
        for (size, mode) in cases {
            let image = UIGraphicsImageRenderer(size: size).image { context in
                UIColor.orange.setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
            let artwork = try tile(for: image.withRenderingMode(.alwaysOriginal))
            XCTAssertEqual(artwork.bounds.size, CGSize(width: 44, height: 44))
            XCTAssertEqual(artwork.contentMode, mode)
            XCTAssertEqual(artwork.image?.renderingMode, .alwaysOriginal)
            XCTAssertTrue(artwork.clipsToBounds)
            XCTAssertGreaterThan(artwork.layer.cornerRadius, 0)
        }
    }

    @MainActor
    func testDefaultTintFollowsTheHostAfterPreloadingAndAcrossPageChanges() throws {
        // Create two host tints and a flow with no tint of its own.
        let firstTint = UIColor(red: 0.55, green: 0.18, blue: 0.75, alpha: 1)
        let nextTint = UIColor(red: 0.16, green: 0.62, blue: 0.35, alpha: 1)
        let controller = WelcomeViewController(pages: [
            optionsPage("first", choices: [WelcomeOption(id: "samples", title: "Samples", initiallySelected: true)]),
            optionsPage("second", choices: [WelcomeOption(id: "sync", title: "Sync", initiallySelected: true)])
        ])

        // Loading before presentation must not turn UIKit's fallback tint into a permanent override.
        XCTAssertNil(WelcomeAppearance().tintColor)
        controller.loadViewIfNeeded()
        let host = ViewHost(controller, tintColor: firstTint)
        defer { host.close() }
        XCTAssertTrue(controller.view.window === host.window)
        try assertAccent(firstTint, for: "welcome.option.first.samples", in: controller)

        // Changing the host's tint updates the visible page.
        host.window.tintColor = nextTint
        layout(controller)
        try assertAccent(nextTint, for: "welcome.option.first.samples", in: controller)

        // Toggling an option keeps the current tint.
        let option: UIControl = try find("welcome.option.first.samples", in: controller.view)
        option.sendActions(for: .touchUpInside)
        XCTAssertFalse(option.isSelected)
        try assertAccent(nextTint, for: "welcome.option.first.samples", in: controller)

        // A page that wasn't on screen when the tint changed must also read the current tint.
        try tap("welcome.primary", in: controller)
        layout(controller)
        XCTAssertEqual(controller.currentPageID, "second")
        try assertAccent(nextTint, for: "welcome.option.second.sync", in: controller)
    }

    @MainActor
    func testExplicitTintOverridesTheHostUntilTheRootViewOverrideIsCleared() throws {
        // A flow with its own tint uses it, even in a window with a different one.
        let overrideTint = UIColor(red: 0.9, green: 0.42, blue: 0.08, alpha: 1)
        let hostTint = UIColor(red: 0.2, green: 0.65, blue: 0.55, alpha: 1)
        var appearance = WelcomeAppearance()
        appearance.tintColor = overrideTint
        let controller = WelcomeViewController(
            pages: [optionsPage("choices", choices: [
                WelcomeOption(id: "samples", title: "Samples", initiallySelected: true)
            ])],
            appearance: appearance
        )
        controller.loadViewIfNeeded()
        let host = ViewHost(controller, tintColor: .purple)
        defer { host.close() }
        try assertAccent(overrideTint, for: "welcome.option.choices.samples", in: controller)

        // The flow's tint still wins after the host's tint changes.
        host.window.tintColor = hostTint
        layout(controller)
        try assertAccent(overrideTint, for: "welcome.option.choices.samples", in: controller)

        // UIKit's normal nil-tint behavior remains available after setting an explicit appearance.
        controller.view.tintColor = nil
        layout(controller)
        try assertAccent(hostTint, for: "welcome.option.choices.samples", in: controller)
    }

    @MainActor
    func testDynamicHostTintResolvesTheOptionSwitchWhenTheColorAppearanceChanges() throws {
        // Host the flow in a window whose tint differs between light and dark appearances.
        let lightTint = UIColor(red: 0.65, green: 0.15, blue: 0.35, alpha: 1)
        let darkTint = UIColor(red: 0.95, green: 0.45, blue: 0.65, alpha: 1)
        let tint = UIColor { traits in
            traits.userInterfaceStyle == .dark ? darkTint : lightTint
        }
        let controller = WelcomeViewController(pages: [
            optionsPage("choices", choices: [WelcomeOption(id: "samples", title: "Samples", initiallySelected: true)])
        ])
        let host = ViewHost(controller, tintColor: tint)
        defer { host.close() }

        // In light appearance, the option's switch uses the light tint.
        controller.overrideUserInterfaceStyle = .light
        layout(controller)
        try assertAccent(tint, for: "welcome.option.choices.samples", in: controller)
        let option: UIControl = try find("welcome.option.choices.samples", in: controller.view)
        let optionSwitch = try XCTUnwrap(descendants(option).compactMap { $0 as? UISwitch }.first)
        XCTAssertEqual(optionSwitch.onTintColor?.resolvedColor(with: optionSwitch.traitCollection), lightTint)

        // Switching to dark appearance re-resolves the switch to the dark tint.
        controller.overrideUserInterfaceStyle = .dark
        layout(controller)
        try assertAccent(tint, for: "welcome.option.choices.samples", in: controller)
        XCTAssertEqual(optionSwitch.onTintColor?.resolvedColor(with: optionSwitch.traitCollection), darkTint)
    }
}
