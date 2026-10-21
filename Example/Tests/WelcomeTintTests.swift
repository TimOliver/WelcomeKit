import UIKit
import XCTest
@testable import WelcomeKit

/// How the flow inherits or overrides the host's tint.
final class WelcomeTintTests: XCTestCase {

    @MainActor
    func testDefaultTintFollowsTheHostAfterPreloadingAndAcrossPageChanges() throws {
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

        host.window.tintColor = nextTint
        layout(controller)
        try assertAccent(nextTint, for: "welcome.option.first.samples", in: controller)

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

        controller.overrideUserInterfaceStyle = .light
        layout(controller)
        try assertAccent(tint, for: "welcome.option.choices.samples", in: controller)
        let option: UIControl = try find("welcome.option.choices.samples", in: controller.view)
        let optionSwitch = try XCTUnwrap(descendants(option).compactMap { $0 as? UISwitch }.first)
        XCTAssertEqual(optionSwitch.onTintColor?.resolvedColor(with: optionSwitch.traitCollection), lightTint)

        controller.overrideUserInterfaceStyle = .dark
        layout(controller)
        try assertAccent(tint, for: "welcome.option.choices.samples", in: controller)
        XCTAssertEqual(optionSwitch.onTintColor?.resolvedColor(with: optionSwitch.traitCollection), darkTint)
    }
}
