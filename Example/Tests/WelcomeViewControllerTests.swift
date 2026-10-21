import UIKit
import XCTest
@testable import WelcomeKit
@testable import WelcomeKitExample

final class WelcomeViewControllerTests: XCTestCase {

    // MARK: - Navigation & Outcomes

    @MainActor
    func testRenderedAnswersSurviveNavigationAcrossOptionPages() throws {
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            optionsPage("preferences", choices: [
                WelcomeOption(id: "sync", title: "Sync", initiallySelected: true),
                WelcomeOption(id: "samples", title: "Samples")
            ]),
            informationPage("information"),
            optionsPage("privacy", choices: [WelcomeOption(id: "analytics", title: "Analytics")]),
            informationPage("finish")
        ], entrance: nil)
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertFalse(isShown(back))
        XCTAssertTrue(isShown(skip))

        let initialSync: UIControl = try find("welcome.option.preferences.sync", in: controller.view)
        XCTAssertTrue(initialSync.isSelected)
        initialSync.sendActions(for: .touchUpInside)
        XCTAssertFalse(initialSync.isSelected)
        let samples: UIControl = try find("welcome.option.preferences.samples", in: controller.view)
        XCTAssertFalse(samples.isSelected)
        XCTAssertTrue(samples.accessibilityActivate())
        XCTAssertTrue(samples.isSelected)
        XCTAssertTrue(samples.accessibilityTraits.contains(.selected))
        XCTAssertTrue(recorder.outcomes.isEmpty)

        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "information")
        XCTAssertTrue(isShown(back))
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "privacy")
        XCTAssertTrue(isShown(skip))
        let analytics: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)
        analytics.sendActions(for: .touchUpInside)
        XCTAssertTrue(analytics.isSelected)
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "finish")
        XCTAssertFalse(isShown(skip))

        // A relayout must not disturb the restored answers on the way back.
        layout(controller)
        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "privacy")
        XCTAssertTrue(isShown(skip))
        let restoredAnalytics: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)
        XCTAssertTrue(restoredAnalytics.isSelected)
        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "information")
        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "preferences")
        XCTAssertFalse(isShown(back))

        // Back does nothing on the first page, even if its action is sent.
        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "preferences")
        let restoredSync: UIControl = try find("welcome.option.preferences.sync", in: controller.view)
        let restoredSamples: UIControl = try find("welcome.option.preferences.samples", in: controller.view)
        XCTAssertFalse(restoredSync.isSelected)
        XCTAssertTrue(restoredSamples.isSelected)
        restoredSamples.sendActions(for: .touchUpInside)

        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        XCTAssertTrue(recorder.outcomes.isEmpty)
        try tap("welcome.primary", in: controller)

        XCTAssertEqual(recorder.outcomes, [.completed(WelcomeAnswers(values: [
            "sync": false, "samples": false, "analytics": true
        ]))])
        XCTAssertTrue(controller.parent === host.container)
        XCTAssertTrue(controller.view.superview === host.container.view)
        let pages: UIScrollView = try find("welcome.pages", in: controller.view)
        XCTAssertFalse(pages.isUserInteractionEnabled)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertFalse(primary.isEnabled)
        XCTAssertFalse(back.isEnabled)
        primary.sendActions(for: .touchUpInside)
        back.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.currentPageID, "finish")
        XCTAssertEqual(recorder.outcomes.count, 1)
    }

    @MainActor
    func testSkipDiscardsPendingEditsAndReportsOneOutcome() throws {
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            optionsPage("privacy", choices: [WelcomeOption(id: "analytics", title: "Analytics")]),
            informationPage("finish")
        ])
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }
        let option: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertTrue(skip.isEnabled)

        option.sendActions(for: .touchUpInside)
        XCTAssertTrue(option.isSelected)
        XCTAssertTrue(recorder.outcomes.isEmpty)
        try tap("welcome.skip", in: controller)
        XCTAssertEqual(recorder.outcomes, [.skipped])
        XCTAssertTrue(controller.parent === host.container)
        XCTAssertFalse(skip.isEnabled)

        try tap("welcome.primary", in: controller)
        try tap("welcome.skip", in: controller)
        XCTAssertEqual(controller.currentPageID, "privacy")
        XCTAssertEqual(recorder.outcomes, [.skipped])
    }

    @MainActor
    func testPresentsAsACenteredSheetOnWideScreensAndFullScreenOnCompactOnes() throws {
        let compact = UITraitCollection(horizontalSizeClass: .compact)
        let regular = UITraitCollection(horizontalSizeClass: .regular)
        let presenter = UIViewController()
        func adaptiveStyle(of controller: WelcomeViewController,
                           for traits: UITraitCollection) throws -> UIModalPresentationStyle? {
            let transitioning = try XCTUnwrap(controller.transitioningDelegate)
            let presentation = try XCTUnwrap(transitioning.presentationController?(
                forPresented: controller, presenting: presenter, source: presenter))
            return presentation.delegate?.adaptivePresentationStyle?(for: presentation, traitCollection: traits)
        }

        // By default the flow supplies its own presentation everywhere: a centered sheet where the
        // width is regular, and covering the screen where it's compact, over the blurred app.
        let controller = WelcomeViewController(pages: [informationPage("only")])
        XCTAssertEqual(controller.modalPresentationStyle, .custom)
        XCTAssertEqual(try adaptiveStyle(of: controller, for: compact), UIModalPresentationStyle.none)
        XCTAssertEqual(try adaptiveStyle(of: controller, for: regular), UIModalPresentationStyle.none)

        // A host that asks for full screen gets the system's full-screen presentation instead.
        let fullScreen = WelcomeViewController(pages: [informationPage("only")])
        fullScreen.modalPresentationStyle = .fullScreen
        XCTAssertEqual(fullScreen.modalPresentationStyle, .fullScreen)
    }

    @MainActor
    func testSinglePageUsesHostStringsAndLeavesModalDismissalToTheHost() async throws {
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(
            pages: [informationPage("only")],
            strings: WelcomeStrings(back: "Previous", skip: "Later", continue: "Next", getStarted: "Start Exploring")
        )
        controller.delegate = recorder
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        XCTAssertTrue(host.presenter.presentedViewController === controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)

        // The only page is both the first and the last, so neither Back nor Skip applies.
        XCTAssertFalse(isShown(try navigationButton("welcome.back", in: controller)))
        XCTAssertFalse(isShown(try navigationButton("welcome.skip", in: controller)))
        XCTAssertEqual(primary.configuration?.title, "Start Exploring")
        XCTAssertEqual(progress.numberOfPages, 1)
        XCTAssertEqual(progress.currentPage, 0)
        XCTAssertTrue(controller.isModalInPresentation)

        primary.sendActions(for: .touchUpInside)

        XCTAssertEqual(recorder.outcomes, [.completed(WelcomeAnswers(values: [:]))])
        XCTAssertTrue(host.presenter.presentedViewController === controller)
        XCTAssertFalse(controller.isBeingDismissed)
        XCTAssertFalse(primary.isEnabled)
        await host.dismiss()
    }

    // MARK: - Tint Inheritance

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

    // MARK: - Page Lifecycle & Interrupted Transitions

    @MainActor
    func testMediaActivatesOnlyWhenVisibleAndSettledAndBalancesLifecycleCalls() throws {
        var events: [String] = []
        var createdMedia = 0
        @MainActor func media(_ id: String) -> WelcomeMedia {
            WelcomeMedia {
                createdMedia += 1
                let view = LifecycleMediaView()
                view.onActive = { events.append("active:\(id)") }
                view.onInactive = { events.append("inactive:\(id)") }
                return view
            }
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media("first")),
            informationPage("second", media: media("second"))
        ])
        XCTAssertEqual(createdMedia, 0)
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        XCTAssertGreaterThan(createdMedia, 0)
        XCTAssertTrue(events.isEmpty)

        appear(controller)
        controller.scrollViewDidEndDecelerating(collection)
        XCTAssertEqual(events, ["active:first"])

        controller.scrollViewWillBeginDragging(collection)
        collection.setContentOffset(CGPoint(x: collection.bounds.width * 0.4, y: 0), animated: false)
        layout(controller)
        XCTAssertEqual(events, ["active:first", "inactive:first"])

        collection.setContentOffset(CGPoint(x: collection.bounds.width, y: 0), animated: false)
        layout(controller)
        controller.scrollViewDidEndDecelerating(collection)
        controller.scrollViewDidEndDecelerating(collection)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(events, ["active:first", "inactive:first", "active:second"])

        disappear(controller)
        XCTAssertEqual(events, ["active:first", "inactive:first", "active:second", "inactive:second"])
        appear(controller)
        XCTAssertEqual(events.last, "active:second")
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(events, [
            "active:first", "inactive:first", "active:second", "inactive:second",
            "active:second", "inactive:second"
        ])
        disappear(controller)
        appear(controller)
        XCTAssertEqual(events.count, 6)
    }

    @MainActor
    func testMediaIsCreatedOncePerPageForTheLifeOfTheFlow() throws {
        var createdMedia = 0
        let media = WelcomeMedia {
            createdMedia += 1
            return LifecycleMediaView()
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media), informationPage("second", media: media)
        ])
        XCTAssertEqual(createdMedia, 0)
        let host = ViewHost(controller)
        defer { host.close() }
        XCTAssertEqual(createdMedia, 2)

        // Relayout, paging away, and paging back must all reuse the same views.
        layout(controller)
        try tap("welcome.primary", in: controller)
        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertEqual(createdMedia, 2)
    }

    @MainActor
    func testInterruptedAnimatedNavigationKeepsItsTargetOnSameSizeReappearance() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Animated navigation is disabled by the system Reduce Motion setting.")
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ])
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertTrue(controller.view.window === host.window)
        XCTAssertTrue(skip.isEnabled)
        let viewportSize = collection.bounds.size

        primary.sendActions(for: .touchUpInside)

        // The buttons stay enabled mid-transition.
        XCTAssertTrue(primary.isEnabled)
        XCTAssertTrue(skip.isEnabled)
        XCTAssertEqual(controller.currentPageID, "first")
        // Dismiss before the animation advances from the starting page. Mutating
        // contentOffset here would cancel the animation through a different path.
        await host.dismiss()

        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(collection.contentOffset.x, viewportSize.width, accuracy: 0.5)
        await host.present(controller)
        layout(controller)
        XCTAssertEqual(collection.bounds.size, viewportSize)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(collection.contentOffset.x, viewportSize.width, accuracy: 0.5)
        XCTAssertEqual(progress.currentPage, 1)
        XCTAssertTrue(primary.isEnabled)
        XCTAssertTrue(skip.isEnabled)
        XCTAssertTrue(back.isEnabled)
        XCTAssertTrue(isShown(back))
        XCTAssertTrue(collection.isScrollEnabled)

        // Back starts the reverse transition. Taps while it is in flight redirect it from its
        // destination: Continue heads back to the second page, then Back to the first again.
        back.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertTrue(primary.isEnabled)
        primary.sendActions(for: .touchUpInside)
        back.sendActions(for: .touchUpInside)
        await host.dismiss()
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertFalse(isShown(back))
    }

    @MainActor
    func testBackCompletesAfterAViewportResizeInterruptsIt() throws {
        var firstPageActivations = 0
        var firstPageDeactivations = 0
        var firstPageMedia: LifecycleMediaView?
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 80 }
            view.onActive = { firstPageActivations += 1 }
            view.onInactive = { firstPageDeactivations += 1 }
            firstPageMedia = view
            return view
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer {
            disappear(controller)
            host.close()
        }
        try tap("welcome.primary", in: controller)
        appear(controller)
        XCTAssertEqual(controller.currentPageID, "second")

        // Resize while Back's transition is still in flight. The resize keeps its destination.
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        try tap("welcome.back", in: controller)
        controller.view.frame.size = CGSize(width: 844, height: 390)
        layout(controller)

        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertEqual(collection.contentOffset.x, 0, accuracy: 0.5)
        XCTAssertTrue(collection.isScrollEnabled)
        XCTAssertFalse(isShown(try navigationButton("welcome.back", in: controller)))
        XCTAssertTrue(isShown(try navigationButton("welcome.skip", in: controller)))

        // Resizing settles the requested page and activates its media exactly once.
        XCTAssertTrue(try XCTUnwrap(firstPageMedia).isActive)
        XCTAssertEqual(firstPageActivations - firstPageDeactivations, 1)
    }

    @MainActor
    func testBackAndSkipFadeWithTheScrollPosition() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        appear(controller)
        let width = collection.bounds.width

        // Back fades in over the swipe away from the first page.
        controller.scrollViewWillBeginDragging(collection)
        collection.contentOffset.x = width * 0.3
        XCTAssertEqual(back.alpha, 0.3, accuracy: 0.01)
        XCTAssertFalse(back.isHidden)
        XCTAssertEqual(skip.alpha, 1)

        // Skip fades out over the swipe toward the last page.
        collection.contentOffset.x = width * 1.75
        XCTAssertEqual(back.alpha, 1)
        XCTAssertEqual(skip.alpha, 0.25, accuracy: 0.01)

        // Once fully transparent, a button leaves hit testing and VoiceOver.
        collection.contentOffset.x = width * 2
        XCTAssertTrue(skip.isHidden)
        collection.contentOffset.x = 0
        XCTAssertTrue(back.isHidden)
        XCTAssertTrue(isShown(skip))
    }

    @MainActor
    func testPrimaryTitleFollowsTheDestinationBeforeThePageSettles() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        appear(controller)
        let strings = WelcomeStrings()
        XCTAssertEqual(primary.configuration?.title, strings.continue)

        // Releasing a swipe toward the last page shows Get Started while the page decelerates.
        controller.scrollViewWillBeginDragging(collection)
        collection.contentOffset.x = collection.bounds.width * 0.3
        XCTAssertEqual(primary.configuration?.title, strings.continue)
        var target = CGPoint(x: collection.bounds.width, y: 0)
        controller.scrollViewWillEndDragging(collection, withVelocity: CGPoint(x: 1, y: 0),
                                             targetContentOffset: &target)
        XCTAssertEqual(primary.configuration?.title, strings.getStarted)
        XCTAssertEqual(controller.currentPageID, "first")

        // A swipe that springs back restores Continue as soon as it's released.
        target = .zero
        controller.scrollViewWillEndDragging(collection, withVelocity: .zero, targetContentOffset: &target)
        XCTAssertEqual(primary.configuration?.title, strings.continue)
    }

    @MainActor
    func testContinueShowsGetStartedAsTheTransitionToTheLastPageStarts() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Button transitions settle immediately when Reduce Motion is enabled.")
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let strings = WelcomeStrings()

        // The title changes as soon as Continue is tapped, while the page is still moving.
        primary.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertEqual(primary.configuration?.title, strings.getStarted)
        await host.dismiss()
    }

    @MainActor
    func testContinueEasesIntoTheNextPageWithBothPagesAndTheFadesInStep() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Button transitions settle immediately when Reduce Motion is enabled.")
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let pages: UIScrollView = try find("welcome.pages", in: controller.view)
        let first = try XCTUnwrap((try find("welcome.content.first", in: controller.view) as UIScrollView).superview)
        let second = try XCTUnwrap((try find("welcome.content.second", in: controller.view) as UIScrollView).superview)
        let back = try navigationButton("welcome.back", in: controller)
        let width = pages.bounds.width

        try tap("welcome.primary", in: controller)

        // Back fades on the same spring as the pages, rather than jumping to its end state.
        let scroll = try XCTUnwrap(pages.layer.animation(forKey: "bounds.origin") as? CASpringAnimation)
        let fade = try XCTUnwrap(back.layer.animation(forKey: "opacity") as? CASpringAnimation)
        XCTAssertEqual(fade.settlingDuration, scroll.settlingDuration, accuracy: 0.001)
        XCTAssertEqual(fade.damping, scroll.damping, accuracy: 0.001)
        XCTAssertFalse(back.isHidden)

        // Sample what's on screen: both pages stay in place while it slows into the second page.
        var samples: [CGFloat] = []
        for _ in 0..<60 where controller.currentPageID == "first" {
            try await Task.sleep(nanoseconds: 16_000_000)
            samples.append(pages.layer.presentation()?.bounds.origin.x ?? pages.contentOffset.x)
            XCTAssertTrue(first.superview === pages && second.superview === pages)
        }
        XCTAssertEqual(controller.currentPageID, "second")
        let moving = samples.filter { $0 > 0.5 && $0 < width - 0.5 }
        XCTAssertGreaterThan(moving.count, 3, "The page should pass through intermediate positions")
        if let firstStep = moving.first, moving.count > 2 {
            let lastStep = moving[moving.count - 1] - moving[moving.count - 2]
            XCTAssertGreaterThan(firstStep, lastStep, "The movement should slow as it settles")
        }

        // The page lands exactly in place, with Back shown.
        XCTAssertEqual(pages.contentOffset.x, width, accuracy: 0.01)
        XCTAssertTrue(isShown(back))
        await host.dismiss()
    }

    @MainActor
    func testTapsDuringAPageChangeCarryOnFromItsDestination() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Button transitions settle immediately when Reduce Motion is enabled.")
        }
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third"), informationPage("fourth")
        ], entrance: nil)
        controller.delegate = recorder
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let pages: UIScrollView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let width = pages.bounds.width

        func waitToSettle() async throws {
            for _ in 0..<80 where pages.layer.animationKeys()?.isEmpty == false {
                try await Task.sleep(nanoseconds: 16_000_000)
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }

        // Two quick taps move two pages, the second redirecting the first transition.
        primary.sendActions(for: .touchUpInside)
        primary.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.currentPageID, "first")
        try await waitToSettle()
        XCTAssertEqual(controller.currentPageID, "third")
        XCTAssertEqual(pages.contentOffset.x, width * 2, accuracy: 0.5)

        // Heading to the last page the button reads Get Started, but a tap before it arrives
        // doesn't finish the flow past that page's content.
        primary.sendActions(for: .touchUpInside)
        XCTAssertEqual(primary.configuration?.title, WelcomeStrings().getStarted)
        primary.sendActions(for: .touchUpInside)
        try await waitToSettle()
        XCTAssertEqual(controller.currentPageID, "fourth")
        XCTAssertTrue(recorder.outcomes.isEmpty)

        // Once the last page has landed, Get Started finishes the flow.
        primary.sendActions(for: .touchUpInside)
        XCTAssertEqual(recorder.outcomes.count, 1)
        await host.dismiss()
    }

    @MainActor
    func testLayoutDuringARubberBandDoesNotDisturbTheScrollPosition() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let pages: UIScrollView = try find("welcome.pages", in: controller.view)

        // Pulled past the first page, as when the user rubber-bands, a layout pass, such as the one
        // releasing the swipe requests, must leave the scroll position for the scroll view to bounce back.
        controller.scrollViewWillBeginDragging(pages)
        pages.contentOffset.x = -60
        var target = CGPoint.zero
        controller.scrollViewWillEndDragging(pages, withVelocity: .zero, targetContentOffset: &target)
        controller.view.layoutIfNeeded()
        XCTAssertEqual(pages.contentOffset.x, -60, accuracy: 0.5)
        XCTAssertEqual(controller.currentPageID, "first")
    }

    @MainActor
    func testSkipInterruptsASwipe() throws {
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ])
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        appear(controller)

        controller.scrollViewWillBeginDragging(collection)
        collection.setContentOffset(CGPoint(x: collection.bounds.width * 0.5, y: 0), animated: false)
        XCTAssertTrue(try navigationButton("welcome.skip", in: controller).isEnabled)
        try tap("welcome.skip", in: controller)

        XCTAssertEqual(recorder.outcomes, [.skipped])
        XCTAssertFalse(collection.isUserInteractionEnabled)
    }

    @MainActor
    func testInterruptedUserDragSnapsToTheNearestPageBeforeReappearing() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ])
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        appear(controller)
        let width = collection.bounds.width

        let expectations: [(Double, Int, WelcomePage.ID)] = [(0.65, 1, "second"), (0.35, 0, "first")]
        for (partialOffset, expectedIndex, expectedID) in expectations {
            controller.scrollViewWillBeginDragging(collection)
            collection.setContentOffset(CGPoint(x: width * CGFloat(partialOffset), y: 0), animated: false)
            layout(controller)

            // Continue stays enabled during the drag, but a tap doesn't fight the user's finger.
            XCTAssertTrue(primary.isEnabled)
            primary.sendActions(for: .touchUpInside)

            // There is no drag/deceleration completion callback before disappearance.
            disappear(controller)
            XCTAssertEqual(controller.currentPageID, expectedID)
            XCTAssertEqual(collection.contentOffset.x, width * CGFloat(expectedIndex), accuracy: 0.5)
            appear(controller)
            layout(controller)

            XCTAssertEqual(controller.currentPageID, expectedID)
            XCTAssertEqual(collection.contentOffset.x, width * CGFloat(expectedIndex), accuracy: 0.5)
            XCTAssertEqual(progress.currentPage, expectedIndex)
            XCTAssertTrue(primary.isEnabled)
            XCTAssertTrue(collection.isScrollEnabled)
        }
    }

    @MainActor
    func testPageIndicatorFollowsTheScrollBeforeThePageSettles() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let width = collection.bounds.width

        // Past halfway to the next page, the indicator moves while the flow stays on the first page.
        collection.contentOffset.x = width * 0.6
        XCTAssertEqual(progress.currentPage, 1)
        XCTAssertEqual(controller.currentPageID, "first")

        // Dragging back before halfway returns the indicator.
        collection.contentOffset.x = width * 0.4
        XCTAssertEqual(progress.currentPage, 0)
    }

    @MainActor
    func testPageIndicatorDoesNotJumpBackDuringInterruptedSwipes() throws {
        let strings = WelcomeStrings()
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let controller = WelcomeViewController(pages: [
                informationPage("first"), informationPage("second"),
                informationPage("third"), informationPage("fourth")
            ], entrance: nil)
            controller.view.semanticContentAttribute = direction
            let host = ViewHost(controller)
            defer { host.close() }
            layout(controller)
            appear(controller)
            let pages: UIScrollView = try find("welcome.pages", in: controller.view)
            let progress: UIPageControl = try find("welcome.progress", in: controller.view)
            let primary: UIButton = try find("welcome.primary", in: controller.view)
            let isRightToLeft = direction == .forceRightToLeft
            XCTAssertEqual(controller.view.effectiveUserInterfaceLayoutDirection,
                           isRightToLeft ? .rightToLeft : .leftToRight)

            func offset(for position: CGFloat) -> CGPoint {
                CGPoint(x: pages.bounds.width * (isRightToLeft ? 3 - position : position), y: 0)
            }

            // Each new drag catches the previous swipe before deceleration finishes. The live
            // page reaches the fourth page while the flow's settled page is still the first.
            // Then reverse direction and release a short drag back toward the third page.
            let swipes: [(position: CGFloat, destination: CGFloat)] = [
                (0.65, 1), (1.65, 2), (2.65, 3), (2.35, 2), (2.2, 2)
            ]
            var visibleIndex = 0
            for swipe in swipes {
                controller.scrollViewWillBeginDragging(pages)
                XCTAssertEqual(progress.currentPage, visibleIndex,
                               "Catching a moving page must not flash the last settled page's dot.")
                XCTAssertEqual(primary.configuration?.title, strings.continue,
                               "A new drag must discard the previous swipe's destination title.")

                pages.contentOffset = offset(for: swipe.position)
                visibleIndex = Int(swipe.position.rounded())
                XCTAssertEqual(progress.currentPage, visibleIndex)

                var target = offset(for: swipe.destination)
                controller.scrollViewWillEndDragging(pages, withVelocity: .zero,
                                                     targetContentOffset: &target)
                XCTAssertEqual(progress.currentPage, visibleIndex,
                               "Releasing a swipe must keep the dot on the visible page.")
                XCTAssertEqual(primary.configuration?.title,
                               swipe.destination == 3 ? strings.getStarted : strings.continue)
                controller.scrollViewDidEndDragging(pages, willDecelerate: true)
                XCTAssertEqual(progress.currentPage, visibleIndex)
                XCTAssertEqual(controller.currentPageID, "first")
            }

            // Once a swipe is allowed to finish, the settled state catches up without changing
            // the already-correct dot. A subsequent drag must begin from that same page.
            pages.contentOffset = offset(for: 2)
            controller.scrollViewDidEndDecelerating(pages)
            XCTAssertEqual(controller.currentPageID, "third")
            XCTAssertEqual(progress.currentPage, 2)
            controller.scrollViewWillBeginDragging(pages)
            XCTAssertEqual(progress.currentPage, 2)
            controller.scrollViewDidEndDragging(pages, willDecelerate: false)
            XCTAssertEqual(controller.currentPageID, "third")
            XCTAssertEqual(progress.currentPage, 2)
        }
    }

    // MARK: - Multiline Titles & Entrance Animation

    @MainActor
    func testMultilineTitleIsOneHeadingWithALabelPerLine() throws {
        let title = NSMutableAttributedString(string: "Welcome to\nWelcomeKit")
        title.addAttribute(.foregroundColor, value: UIColor.systemOrange,
                           range: (title.string as NSString).range(of: "WelcomeKit"))
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "welcome", title: .attributed(title))
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // VoiceOver reads the lines together as one heading.
        let heading: UIView = try find("welcome.title.welcome", in: controller.view)
        XCTAssertTrue(heading.isAccessibilityElement)
        XCTAssertTrue(heading.accessibilityTraits.contains(.header))
        XCTAssertEqual(heading.accessibilityLabel, "Welcome to WelcomeKit")

        // Each line keeps its own attributes and sits directly below the previous one.
        let first: UILabel = try find("welcome.title.welcome.0", in: controller.view)
        let second: UILabel = try find("welcome.title.welcome.1", in: controller.view)
        XCTAssertEqual(first.text, "Welcome to")
        XCTAssertEqual(second.text, "WelcomeKit")
        XCTAssertEqual(second.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor,
                       .systemOrange)
        XCTAssertGreaterThan(first.bounds.height, 0)
        XCTAssertEqual(second.frame.minY, first.frame.maxY, accuracy: 0.5)
    }

    @MainActor
    func testEntranceHidesTheFirstPageUntilItSettlesThenRestoresIt() async throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 0.05, stagger: 0.01)
        )
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let page = try XCTUnwrap(scroll.superview)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let skip = try navigationButton("welcome.skip", in: controller)
        // Before the page settles, its elements are hidden beneath the blur, and the footer is
        // hidden along with Skip.
        XCTAssertEqual(line.alpha, 0)
        XCTAssertEqual(isBlurred(line), !UIAccessibility.isReduceMotionEnabled)
        XCTAssertFalse(descendants(page).contains { $0 is UIVisualEffectView })
        XCTAssertEqual(primary.alpha, 0)
        XCTAssertEqual(progress.alpha, 0)
        XCTAssertEqual(skip.alpha, 0)

        // Once it settles, every element returns to rest, its blur is removed, and the footer appears.
        appear(controller)
        for _ in 0..<40 where isBlurred(line) || line.alpha < 1 || primary.alpha < 1 {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(line.alpha, 1)
        XCTAssertEqual(line.transform, .identity)
        XCTAssertFalse(isBlurred(line))
        XCTAssertTrue(line.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(primary.alpha, 1)
        XCTAssertEqual(progress.alpha, 1)
        XCTAssertEqual(skip.alpha, 1)
    }

    @MainActor
    func testEntranceBlursEachElementOnItsOwnLayer() throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("The entrance blur is skipped while VoiceOver or Reduce Motion is on.")
        }
        let controller = WelcomeViewController(
            pages: [WelcomePage(id: "first", title: "Welcome to\nWelcomeKit", body: "Make yourself at home.")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        let first: UILabel = try find("welcome.title.first.0", in: controller.view)
        let second: UILabel = try find("welcome.title.first.1", in: controller.view)
        let body = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? UILabel }
            .first { $0.text == "Make yourself at home." })
        for element in [first, second, body] {
            XCTAssertTrue(isBlurred(element))
        }
        XCTAssertFalse(isBlurred(try XCTUnwrap(first.superview)))
    }

    @MainActor
    func testEntranceWithoutABlurRadiusLeavesElementsSharp() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }
        let controller = WelcomeViewController(
            pages: [informationPage("first")],
            entrance: WelcomeEntrance(duration: 5, blurRadius: 0)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        XCTAssertEqual(line.alpha, 0)
        XCTAssertFalse(isBlurred(line))
    }

    @MainActor
    func testLeavingTheFirstPageDuringItsEntranceRemovesItsBlur() throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("The entrance blur is skipped while VoiceOver or Reduce Motion is on.")
        }
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        XCTAssertTrue(isBlurred(line))

        disappear(controller)
        XCTAssertFalse(isBlurred(line))
        XCTAssertTrue(line.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(line.alpha, 1)
    }

    @MainActor
    func testLeavingTheFirstPageDuringItsEntranceShowsTheFooterImmediately() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        XCTAssertEqual(primary.alpha, 0)
        XCTAssertEqual(progress.alpha, 0)

        disappear(controller)
        XCTAssertEqual(primary.alpha, 1)
        XCTAssertEqual(progress.alpha, 1)
    }

    @MainActor
    func testFirstPageIsVisibleWithoutAnEntrance() throws {
        let controller = WelcomeViewController(pages: [informationPage("first")], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let page = try XCTUnwrap(scroll.superview)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertEqual(line.alpha, 1)
        XCTAssertEqual(primary.alpha, 1)
        XCTAssertFalse(isBlurred(line))
        XCTAssertFalse(descendants(page).contains { $0 is UIVisualEffectView })
    }

    /// Whether a view carries a layer filter, which is how the entrance blurs each element.
    @MainActor
    private func isBlurred(_ view: UIView) -> Bool {
        !(view.layer.filters ?? []).isEmpty
    }

    // MARK: - Media Sizing & Dynamic Type

    @MainActor
    func testMediaSizingUsesAvailableWidthAndUpdatesWhenTheViewportChanges() throws {
        let mediaView = LifecycleMediaView()
        mediaView.height = { $0 / 2 }
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { mediaView }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 240))
        defer { host.close() }
        layout(contentController)
        let firstWidth = try XCTUnwrap(mediaView.measuredWidths.last)
        XCTAssertEqual(firstWidth, 256, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, firstWidth / 2, accuracy: 0.5)

        content.frame.size.width = 500
        layout(contentController)

        let nextWidth = try XCTUnwrap(mediaView.measuredWidths.last)
        XCTAssertEqual(nextWidth, 436, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, nextWidth / 2, accuracy: 0.5)

        content.frame.size.width = 1024
        layout(contentController)
        XCTAssertEqual(try XCTUnwrap(mediaView.measuredWidths.last), 560, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, 280, accuracy: 0.5)
    }

    @MainActor
    func testMediaWithoutAHeightOverrideIsMeasuredBySizeThatFits() throws {
        let mediaView = FittingMediaView()
        let expectedHeight = mediaView.sizeThatFits(CGSize(width: 272, height: CGFloat.greatestFiniteMagnitude)).height
        XCTAssertGreaterThan(expectedHeight, 32)
        XCTAssertLessThan(expectedHeight, 200)
        let content = WelcomePageContentView(page: informationPage("fitting-media", media: WelcomeMedia { mediaView }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(contentController)

        XCTAssertEqual(mediaView.bounds.height, expectedHeight, accuracy: 0.5)
        XCTAssertTrue(mediaView.bounds.contains(mediaView.label.frame))
    }

    @MainActor
    func testImageMediaIsSizedToTheImageAspectRatio() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 50)).image { _ in }
        let mediaView = WelcomeMedia.image(image, accessibilityLabel: "Banner").makeView()

        XCTAssertEqual(mediaView.preferredHeight(forWidth: 300), 75, accuracy: 0.5)
        XCTAssertTrue(mediaView.isAccessibilityElement)
        XCTAssertEqual(mediaView.accessibilityLabel, "Banner")
    }

    @MainActor
    func testImageMediaWithoutADescriptionIsDecorative() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        let mediaView = WelcomeMedia.image(image).makeView()

        XCTAssertFalse(mediaView.isAccessibilityElement)
    }

    @MainActor
    func testLargeDynamicTypeContentScrollsInAShortViewportWithoutShrinkingText() throws {
        let page = WelcomePage(
            id: "large-text",
            title: "Choose how to personalize your experience",
            body: "These options can be changed later. Your preferences stay under your control.",
            options: [
                WelcomeOption(id: "sync", title: "Keep my preferences synchronized",
                              detail: "Make my preferences available on all of my devices."),
                WelcomeOption(id: "analytics", title: "Share anonymous usage information",
                              detail: "Help improve the app with optional reports.")
            ]
        )
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 240))
        defer { host.close() }
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: contentController, in: host)
        layout(contentController)

        let scroll: UIScrollView = try find("welcome.content.large-text", in: content)
        let heading: UILabel = try find("welcome.title.large-text.0", in: content)
        let lastOption: UIControl = try find("welcome.option.large-text.analytics", in: content)
        XCTAssertEqual(content.traitCollection.preferredContentSizeCategory, .accessibilityExtraExtraExtraLarge)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertEqual(scroll.contentSize.width, scroll.bounds.width, accuracy: 0.5)
        XCTAssertGreaterThan(heading.font.pointSize, 34)
        XCTAssertFalse(heading.adjustsFontSizeToFitWidth)
        XCTAssertEqual(heading.numberOfLines, 0)
        XCTAssertGreaterThanOrEqual(lastOption.bounds.height, 64)
        let optionFrame = lastOption.convert(lastOption.bounds, to: scroll)
        XCTAssertLessThanOrEqual(optionFrame.maxY, scroll.contentSize.height + 0.5)
    }

    // MARK: - Frame Layout & Reading Direction

    @MainActor
    func testRotationKeepsTheCurrentPageInPlaceInsteadOfScrollingPastOthers() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }
        layout(controller)

        // Move to the last page before appearing, so the moves settle immediately.
        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        appear(controller)
        XCTAssertEqual(controller.currentPageID, "third")

        let pages: UIScrollView = try find("welcome.pages", in: controller.view)
        let page = try XCTUnwrap((try find("welcome.content.third", in: controller.view) as UIScrollView).superview)

        // Rotation lays out inside the system's animation. The scroll view's offset must animate
        // alongside the page's new position, rather than snapping while the pages slide past.
        UIView.animate(withDuration: 0.3) {
            controller.view.frame.size = CGSize(width: 844, height: 390)
            self.layout(controller)
        }
        let scrollMove = pages.layer.animation(forKey: "bounds.origin")
        let pageMove = page.layer.animation(forKey: "position")
        XCTAssertNotNil(scrollMove, "The scroll view's offset change was not animated")
        XCTAssertNotNil(pageMove)
        XCTAssertEqual(scrollMove?.duration ?? 0, pageMove?.duration ?? -1, accuracy: 0.001)

        // Both end with the same page filling the screen.
        XCTAssertEqual(controller.currentPageID, "third")
        XCTAssertEqual(pages.contentOffset.x, page.frame.minX, accuracy: 0.5)
        XCTAssertEqual(page.frame.width, 844, accuracy: 0.5)
    }

    @MainActor
    func testShortScreensPutControlsInOneBottomBarAndPagesSideBySide() throws {
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 160 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media), informationPage("second", media: media),
            informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }
        setVerticalSizeClass(.compact, on: controller, in: host)
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "second")

        let bounds = controller.view.bounds
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        let progressFrame = progress.convert(progress.bounds, to: controller.view)

        // Every control shares one row along the bottom: Back leading with the dots just after it,
        // and Skip beside a primary button taking up to a third of the bar, trailing.
        for frame in [back.frame, skip.frame, primaryFrame, progressFrame] {
            XCTAssertGreaterThan(frame.minY, bounds.midY)
            XCTAssertEqual(frame.midY, primaryFrame.midY, accuracy: 1)
        }
        XCTAssertLessThan(back.frame.maxX, progressFrame.midX)
        XCTAssertLessThan(progressFrame.midX, bounds.midX)
        XCTAssertLessThan(progressFrame.maxX, skip.frame.minX)
        XCTAssertLessThan(skip.frame.maxX, primaryFrame.minX)
        XCTAssertLessThanOrEqual(primaryFrame.width, bounds.width / 2)
        XCTAssertGreaterThan(primaryFrame.width, bounds.width / 4)
        XCTAssertTrue(isShown(back))

        // Back and Skip sit above the footer's background, and stay tappable.
        let footer = try XCTUnwrap(primary.superview)
        let order = try XCTUnwrap(footer.superview).subviews
        XCTAssertGreaterThan(try XCTUnwrap(order.firstIndex(of: back)), try XCTUnwrap(order.firstIndex(of: footer)))
        XCTAssertTrue(controller.view.hitTest(CGPoint(x: back.frame.midX, y: back.frame.midY), with: nil)?
            .isDescendant(of: back) == true)

        // The text leads and the media trails, with nothing above the text but the safe area.
        let title: UIView = try find("welcome.title.second", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.second", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let titleFrame = title.convert(title.bounds, to: controller.view)
        let mediaFrame = mediaView.convert(mediaView.bounds, to: controller.view)
        XCTAssertLessThanOrEqual(titleFrame.maxX, mediaFrame.minX)
        XCTAssertLessThan(titleFrame.maxY, back.frame.minY)
        XCTAssertLessThan(mediaFrame.maxY, back.frame.minY)

        // Scrolling toward the first page slides the dots into Back's place as it fades out.
        let pages: UIScrollView = try find("welcome.pages", in: controller.view)
        let secondPageOffset = pages.contentOffset
        pages.contentOffset.x = secondPageOffset.x - pages.bounds.width / 2
        let halfwayFrame = progress.convert(progress.bounds, to: controller.view)
        pages.contentOffset.x = secondPageOffset.x - pages.bounds.width
        let firstPageFrame = progress.convert(progress.bounds, to: controller.view)
        XCTAssertLessThan(halfwayFrame.minX, progressFrame.minX)
        XCTAssertLessThan(firstPageFrame.minX, halfwayFrame.minX)
        XCTAssertLessThan(firstPageFrame.minX, back.frame.minX)
        pages.contentOffset = secondPageOffset

        // A page without media stays in one column.
        try tap("welcome.primary", in: controller)
        let thirdTitle: UIView = try find("welcome.title.third", in: controller.view)
        let thirdFrame = thirdTitle.convert(thirdTitle.bounds, to: controller.view)
        XCTAssertEqual(thirdFrame.midX, bounds.midX, accuracy: 1)
    }

    @MainActor
    func testShortScreensAtAccessibilitySizesStackThePageButKeepTheBottomBar() throws {
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 240 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media), informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }
        setVerticalSizeClass(.compact, on: controller, in: host)
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: controller, in: host)
        layout(controller)

        // The text keeps the full width below the media, and the page scrolls.
        let title: UIView = try find("welcome.title.first", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        XCTAssertGreaterThanOrEqual(title.convert(title.bounds, to: scroll).minY,
                                    mediaView.convert(mediaView.bounds, to: scroll).maxY)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // The controls stay in the bottom bar.
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertGreaterThan(skip.frame.minY, controller.view.bounds.midY)
    }

    @MainActor
    func testMediaChoosesItsOwnSizeBesideTheText() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 200)).image { _ in }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "First", media: .image(image))
        ], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }
        setVerticalSizeClass(.compact, on: controller, in: host)

        // A tall image scales down to fit the short screen beside the text instead of scrolling,
        // and sits centered in its column at its own width.
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let imageView = try XCTUnwrap(descendants(scroll).first { $0 is UIImageView && $0.superview !== scroll })
        XCTAssertEqual(imageView.bounds.width * 2, imageView.bounds.height, accuracy: 1)
        XCTAssertLessThanOrEqual(scroll.contentSize.height, scroll.bounds.height + 0.5)
        let title: UIView = try find("welcome.title.first", in: controller.view)
        XCTAssertLessThanOrEqual(title.convert(title.bounds, to: controller.view).maxX,
                                 imageView.convert(imageView.bounds, to: controller.view).minX)
    }

    @MainActor
    func testViewportResizeKeepsTheSelectedPageAndControlsInsideTheSafeArea() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ])
        let host = ViewHost(controller)
        defer { host.close() }
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "second")

        // Model a wide presentation with asymmetric cutouts and a bottom inset.
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 30, bottom: 24, right: 12)
        controller.view.frame.size = CGSize(width: 900, height: 400)
        layout(controller)

        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let safeBounds = controller.view.bounds.inset(by: controller.view.safeAreaInsets)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(progress.currentPage, 1)

        // Back leads and Skip trails at the top of the safe area, each a full touch target.
        let backFrame = try navigationButton("welcome.back", in: controller).frame
        let skipFrame = try navigationButton("welcome.skip", in: controller).frame
        for frame in [backFrame, skipFrame] {
            XCTAssertTrue(safeBounds.contains(frame))
            XCTAssertGreaterThanOrEqual(frame.width, 44)
            XCTAssertGreaterThanOrEqual(frame.height, 44)
        }
        XCTAssertLessThan(backFrame.maxX, skipFrame.minX)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertTrue(safeBounds.contains(primaryFrame))
        XCTAssertGreaterThanOrEqual(primaryFrame.width, 44)
        XCTAssertGreaterThanOrEqual(primaryFrame.height, 44)
        XCTAssertLessThanOrEqual(primaryFrame.width, WelcomeAppearance().maximumContentWidth)
        XCTAssertEqual(primaryFrame.midX, safeBounds.midX, accuracy: 0.5)
        XCTAssertEqual(collection.contentOffset.x, collection.bounds.width, accuracy: 0.5)
        let page = try XCTUnwrap((try find("welcome.content.second", in: controller.view) as UIScrollView).superview)
        XCTAssertEqual(page.bounds.size, collection.bounds.size)

        // Pages run edge to edge beneath the controls, with the visible content inset clear of them.
        try assertPageContentClearsControls("second", in: controller)
    }

    @MainActor
    func testLongNavigationTitlesRemainAccessibleAndPrimaryWrapsAtAccessibilitySizes() throws {
        let strings = WelcomeStrings(back: "Previous page", skip: "Maybe later",
                                     continue: "Continue to the next page", getStarted: "Start exploring the example")
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second"), informationPage("third")],
            strings: strings
        )
        let host = ViewHost(controller, size: CGSize(width: 320, height: 568))
        defer { host.close() }
        try tap("welcome.primary", in: controller)
        setContentSizeCategory(.accessibilityLarge, on: controller, in: host)
        layout(controller)

        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertLessThanOrEqual(primaryFrame.maxY, controller.view.bounds.height)
        try assertPageContentClearsControls("second", in: controller)

        // Like bar items, Back and Skip keep a fixed text size, and Back shows only its chevron.
        // The complete supplied titles remain available to VoiceOver and, enlarged, to the
        // Large Content Viewer.
        for (button, expectedTitle) in [(back, strings.back), (skip, strings.skip)] {
            let configuration = try XCTUnwrap(button.configuration)
            XCTAssertEqual(configuration.title, button === back ? nil : expectedTitle)
            XCTAssertEqual(button.accessibilityLabel, expectedTitle)
            XCTAssertTrue(button.showsLargeContentViewer)
            XCTAssertEqual(button.largeContentTitle, expectedTitle)
            XCTAssertTrue(button.interactions.contains { $0 is UILargeContentViewerInteraction })
            XCTAssertTrue(controller.view.bounds.contains(button.frame))
        }
        XCTAssertNotNil(back.configuration?.image)
        XCTAssertLessThan(back.frame.maxX, skip.frame.minX)

        let configuration = try XCTUnwrap(primary.configuration)
        let label = try XCTUnwrap(primary.titleLabel)
        XCTAssertEqual(configuration.title, strings.continue)
        XCTAssertEqual(configuration.titleLineBreakMode, .byWordWrapping)
        XCTAssertGreaterThanOrEqual(primary.bounds.width, 44)
        XCTAssertGreaterThanOrEqual(primary.bounds.height, 44)
        XCTAssertGreaterThan(label.bounds.width, 0)
        XCTAssertFalse(label.adjustsFontSizeToFitWidth)

        let renderedTitle = label.attributedText ?? NSAttributedString(string: label.text ?? "")
        XCTAssertEqual(renderedTitle.string, strings.continue)
        let attributedFont = renderedTitle.length > 0
            ? renderedTitle.attribute(.font, at: 0, effectiveRange: nil) as? UIFont : nil
        let renderedFont = try XCTUnwrap(attributedFont ?? label.font)
        XCTAssertGreaterThan(renderedFont.pointSize, 17)

        // Measure all of the primary title independently, so the button's
        // own line limit or truncation mode cannot hide clipped text.
        let measuredTitle = NSMutableAttributedString(attributedString: renderedTitle)
        renderedTitle.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: renderedTitle.length)) {
            value, range, _ in
            let paragraph = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
                ?? NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            measuredTitle.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }
        let measurementLabel = UILabel()
        measurementLabel.font = label.font
        measurementLabel.numberOfLines = 0
        measurementLabel.lineBreakMode = .byWordWrapping
        measurementLabel.attributedText = measuredTitle
        let requiredHeight = measurementLabel.sizeThatFits(
            CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height
        XCTAssertGreaterThanOrEqual(label.bounds.height + 0.5, requiredHeight, "The primary button clips its title.")
        XCTAssertTrue(primary.bounds.contains(label.convert(label.bounds, to: primary)))
    }

    @MainActor
    func testRightToLeftLayoutMirrorsNavigationAndOptionRows() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"),
            optionsPage("choices", choices: [WelcomeOption(id: "samples", title: "Sample content")]),
            informationPage("third")
        ], entrance: nil)
        // Every page stays in the hierarchy, so trait changes must reach later pages as well.
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }

        // Model an RTL interface throughout the hierarchy. A semantic override
        // on the root view alone only describes that view's immediate content.
        if #available(iOS 17.0, *) {
            controller.traitOverrides.layoutDirection = .rightToLeft
            controller.updateTraitsIfNeeded()
            for view in descendants(controller.view) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(UITraitCollection(layoutDirection: .rightToLeft),
                                                      forChild: controller)
        }
        layout(controller)
        try tap("welcome.primary", in: controller)

        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let option: UIControl = try find("welcome.option.choices.samples", in: controller.view)
        let title = try XCTUnwrap(descendants(option).compactMap { $0 as? UILabel }.first { $0.text == "Sample content" })
        let optionSwitch = try XCTUnwrap(descendants(option).compactMap { $0 as? UISwitch }.first)
        XCTAssertEqual(controller.view.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        XCTAssertEqual(back.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        XCTAssertEqual(option.effectiveUserInterfaceLayoutDirection, .rightToLeft)

        // Back leads on the right and Skip trails on the left, with the backward chevron mirrored.
        XCTAssertTrue(isShown(back))
        XCTAssertTrue(isShown(skip))
        XCTAssertGreaterThan(back.frame.minX, skip.frame.maxX)
        XCTAssertGreaterThan(back.frame.midX, controller.view.bounds.midX)

        // The switch trails the title, so it sits on the left in RTL without overlapping the text.
        XCTAssertLessThanOrEqual(optionSwitch.convert(optionSwitch.bounds, to: option).maxX,
                                 title.convert(title.bounds, to: option).minX)
        XCTAssertTrue(option.bounds.contains(title.convert(title.bounds, to: option)))
        XCTAssertEqual(controller.currentPageID, "choices")

        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertFalse(isShown(back))
    }

    @MainActor
    func testFooterBackgroundAppearsOnlyWhileContentFlowsBeneathIt() throws {
        let tallPage = WelcomePage(id: "choices", title: "Choose how to personalize your experience",
                                   body: "These options can be changed later. Your preferences stay under your control.",
                                   options: [
                                       WelcomeOption(id: "sync", title: "Keep my preferences synchronized"),
                                       WelcomeOption(id: "analytics", title: "Share anonymous usage information")
                                   ])
        let controller = WelcomeViewController(pages: [tallPage, informationPage("short")], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390))
        defer { host.close() }
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: controller, in: host)
        layout(controller)
        appear(controller)

        let background: UIVisualEffectView = try find("welcome.footer.background", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.choices", in: controller.view)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // At the top, the tall page's content runs beneath the footer.
        XCTAssertNotNil(background.effect)
        XCTAssertNil(background.mask)
        XCTAssertFalse(background.isUserInteractionEnabled)

        // Scrolled to the end, the content finishes above the footer.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertNil(background.effect)

        // Swiping toward a page whose content fits, the background switches off past halfway.
        scroll.contentOffset.y = 0
        XCTAssertNotNil(background.effect)
        let collection: UIScrollView = try find("welcome.pages", in: controller.view)
        controller.scrollViewWillBeginDragging(collection)
        collection.contentOffset.x = collection.bounds.width * 0.4
        XCTAssertNotNil(background.effect)
        collection.contentOffset.x = collection.bounds.width * 0.6
        XCTAssertNil(background.effect)
    }

    @MainActor
    func testTopBarOverlapTracksScrollingAndKeepsTheLastOptionReachable() throws {
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let page = WelcomePage(id: "topBar", title: "Choose how to begin", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.headerBottom = 80
        content.contentInsets = UIEdgeInsets(top: 84, left: 0, bottom: 34, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(controller)

        let scroll: UIScrollView = try find("welcome.content.topBar", in: content)
        let option: UIControl = try find("welcome.option.topBar.last", in: content)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertLessThan(content.contentDepthBeneathControls, 0,
                          "Content starts below the top bar, even when the page must scroll.")

        // Scrolling moves the beginning beneath the top controls. Returning to the start
        // clears them again, so the controller can remove the bar's background.
        scroll.contentOffset.y = 64
        XCTAssertGreaterThan(content.contentDepthBeneathControls, 16)
        scroll.contentOffset.y = 0
        XCTAssertLessThan(content.contentDepthBeneathControls, 0)

        // There is no bottom footer to reserve. The last choice remains fully reachable
        // between the top bar and the bottom safe area.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let visibleBounds = content.bounds.inset(by: content.contentInsets)
        let optionFrame = option.convert(option.bounds, to: content)
        XCTAssertTrue(visibleBounds.contains(optionFrame))
        XCTAssertEqual(visibleBounds.maxY - optionFrame.maxY,
                       WelcomePageContentView.scrollingPadding, accuracy: 0.5)
    }

    @MainActor
    func testTallPageScrollsItsLastOptionClearOfTheFooter() throws {
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "choices", title: "Choose how to personalize your experience",
                        body: "These options can be changed later. Your preferences stay under your control.",
                        options: [
                            WelcomeOption(id: "sync", title: "Keep my preferences synchronized",
                                          detail: "Make my preferences available on all of my devices."),
                            WelcomeOption(id: "analytics", title: "Share anonymous usage information",
                                          detail: "Help improve the app with optional reports.")
                        ])
        ], entrance: nil)
        // A landscape phone at an accessibility text size, where the page must scroll.
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390))
        defer { host.close() }
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: controller, in: host)
        layout(controller)

        let skip = try navigationButton("welcome.skip", in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.choices", in: controller.view)
        let heading: UIView = try find("welcome.title.choices", in: controller.view)
        let lastOption: UIControl = try find("welcome.option.choices.analytics", in: controller.view)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // At the top, the heading keeps clear of Back and Skip. A page that must scroll may use
        // their row's height, but never sits under either button.
        let headingFrame = heading.convert(heading.bounds, to: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        XCTAssertFalse(headingFrame.intersects(back.frame))
        XCTAssertFalse(headingFrame.intersects(skip.frame))

        // At the bottom, the last option is fully visible above the footer.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let optionFrame = lastOption.convert(lastOption.bounds, to: controller.view)
        XCTAssertLessThanOrEqual(optionFrame.maxY, progress.convert(progress.bounds, to: controller.view).minY)

        // The wrapped title must not run underneath the switch.
        let title = try XCTUnwrap(descendants(lastOption).compactMap { $0 as? UILabel }.first {
            $0.text == "Share anonymous usage information"
        })
        let optionSwitch = try XCTUnwrap(descendants(lastOption).compactMap { $0 as? UISwitch }.first)
        XCTAssertLessThanOrEqual(title.convert(title.bounds, to: lastOption).maxX,
                                 optionSwitch.convert(optionSwitch.bounds, to: lastOption).minX)
    }

    @MainActor
    func testBackAndSkipMoveInsideTheCornersOnlyWhenPresentedAsASheet() async throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Overriding the window's size class needs iOS 17.")
        }
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")], entrance: nil
        )
        let host = try ModalHost()
        defer { host.close() }
        host.window.traitOverrides.horizontalSizeClass = .compact
        await host.present(controller, forcingFullScreen: false)
        layout(controller)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let safeTop = controller.view.safeAreaInsets.top
        let width = controller.view.bounds.width

        // Presented from a compact width the flow covers the screen, so Back and Skip sit at the
        // top of the safe area like bar items, 16 points from the sides.
        XCTAssertEqual(min(back.frame.minY, skip.frame.minY), safeTop, accuracy: 0.5)
        XCTAssertEqual(back.frame.minX, 16, accuracy: 0.5)
        XCTAssertEqual(skip.frame.maxX, width - 16, accuracy: 0.5)
        XCTAssertEqual(controller.presentationBackgroundView.layer.cornerRadius, 0)
        XCTAssertEqual(controller.presentationBackgroundView.frame, controller.view.bounds)

        // Presented from a regular width it's a sheet, so they move in to sit inside its corners.
        host.window.traitOverrides.horizontalSizeClass = .regular
        host.window.updateTraitsIfNeeded()
        layout(controller)
        XCTAssertEqual(min(back.frame.minY, skip.frame.minY), controller.view.safeAreaInsets.top + 24, accuracy: 0.5)
        XCTAssertEqual(back.frame.minX, 24, accuracy: 0.5)
        XCTAssertEqual(skip.frame.maxX, controller.view.bounds.width - 24, accuracy: 0.5)
        XCTAssertGreaterThan(controller.presentationBackgroundView.layer.cornerRadius, 0)
        XCTAssertEqual(controller.presentationBackgroundView.layer.cornerRadius, controller.view.layer.cornerRadius)

        // Returning to compact width removes the inset corners and fills the entire screen again.
        host.window.traitOverrides.horizontalSizeClass = .compact
        host.window.updateTraitsIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.presentationBackgroundView.layer.cornerRadius, 0)
        XCTAssertEqual(controller.view.layer.cornerRadius, 0)
        XCTAssertEqual(controller.presentationBackgroundView.frame, controller.view.bounds)
        XCTAssertEqual(back.frame.minX, 16, accuracy: 0.5)
        XCTAssertEqual(skip.frame.maxX, controller.view.bounds.width - 16, accuracy: 0.5)
    }

    // MARK: - Sheet Backdrop & Transition

    /// The blur radius a visual effect view is drawing, read from UIKit's backdrop layer.
    @MainActor
    private func blurRadius(of effectView: UIVisualEffectView) -> CGFloat {
        let backdrop = effectView.subviews.first { NSStringFromClass(type(of: $0)).lowercased().contains("backdrop") }
        return backdrop?.layer.value(forKeyPath: "filters.gaussianBlur.inputRadius") as? CGFloat ?? -1
    }

    /// Presents the flow as the sheet by giving the whole window a regular width.
    @available(iOS 17.0, *)
    @MainActor
    private func presentSheet(_ controller: WelcomeViewController, animated: Bool) async throws -> ModalHost {
        let host = try ModalHost()
        host.window.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller, forcingFullScreen: false, animated: animated)
        return host
    }

    /// Waits for UIKit to start a modal animation, then samples it before its fade finishes.
    @MainActor
    private func waitForModalAnimation(_ controller: UIViewController) async throws {
        for _ in 0..<100 where controller.transitionCoordinator?.isAnimated != true {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(controller.transitionCoordinator?.isAnimated == true)
        try await Task.sleep(nanoseconds: 100_000_000)
    }

    /// Checks the actual Core Animation timing, since linear keyframe interpolation alone
    /// does not prevent UIKit from applying an eased curve to the whole dismissal.
    @MainActor
    private func assertLinearDismissalAnimation(on layer: CALayer, forKey key: String,
                                                file: StaticString = #filePath, line: UInt = #line) throws {
        let animation = try XCTUnwrap(layer.animation(forKey: key),
                                      "Missing dismissal animation for \(key)", file: file, line: line)
        XCTAssertEqual(animation.duration, WelcomeSheetAnimator.backdropClearDuration,
                       accuracy: 0.001, file: file, line: line)

        // A nil Core Animation timing function means linear pacing. Explicit linear curves
        // have both Bezier control points on the diagonal, so input and output advance equally.
        if let timing = animation.timingFunction {
            for index in 1...2 {
                var point: [Float] = [0, 0]
                timing.getControlPoint(at: index, values: &point)
                XCTAssertEqual(point[0], point[1], accuracy: 0.0001,
                               "The \(key) dismissal must not ease in or out.", file: file, line: line)
            }
        }
    }

    @MainActor
    func testSheetBlursAndDimsTheAppBehindIt() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try await presentSheet(controller, animated: false)
        defer { host.close() }
        let container = try XCTUnwrap(controller.presentationController?.containerView)
        let blur = try XCTUnwrap(container.subviews.compactMap { $0 as? UIVisualEffectView }.first)
        let dimming = try XCTUnwrap(container.subviews.first {
            $0.backgroundColor != nil && !($0 is UIVisualEffectView) && $0 !== controller.view
        })

        // The blur sits behind the dimming, and both behind the sheet, covering the screen.
        let order = try [blur, dimming, controller.view].map { try XCTUnwrap(container.subviews.firstIndex(of: $0!)) }
        XCTAssertEqual(order, order.sorted())
        XCTAssertEqual(blur.frame, container.bounds)
        XCTAssertEqual(blurRadius(of: blur), 10, accuracy: 0.5)
        XCTAssertEqual(dimming.alpha, 1)

        await host.dismiss()
        XCTAssertNil(blur.superview)
        XCTAssertNil(dimming.superview)
    }

    @MainActor
    func testPresentationAnimationLeavesTheSheetSettled() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let sheetLayer = controller.view.layer
        let originalGroupOpacity = sheetLayer.allowsGroupOpacity
        let host = try ModalHost()
        defer { host.close() }
        host.window.traitOverrides.horizontalSizeClass = .regular
        let presentation = Task { await host.present(controller, forcingFullScreen: false, animated: true) }
        try await waitForModalAnimation(controller)

        // A floating sheet still scales as one surface, including its rounded background.
        XCTAssertFalse(sheetLayer.shouldRasterize, "Arrival keeps the view hierarchy live.")
        XCTAssertFalse(controller.presentationContentView.layer.shouldRasterize)
        let arrivingSheet = try XCTUnwrap(controller.view.layer.presentation())
        XCTAssertGreaterThan(arrivingSheet.opacity, 0)
        XCTAssertLessThan(arrivingSheet.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertLessThan(arrivingSheet.transform.m11, 1)
            XCTAssertGreaterThan(arrivingSheet.transform.m11, 0.9)
        }
        XCTAssertEqual(controller.presentationContentView.alpha, 1)
        XCTAssertEqual(controller.presentationContentView.transform, .identity)
        let background = controller.presentationBackgroundView
        XCTAssertEqual(background.alpha, 1)
        XCTAssertEqual(background.transform, .identity)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertGreaterThan(background.layer.cornerRadius, 0)
        XCTAssertEqual(background.layer.cornerRadius, controller.view.layer.cornerRadius)
        XCTAssertTrue(controller.view.subviews.first === background)
        XCTAssertFalse(background.isUserInteractionEnabled)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)
        await presentation.value
        let container = try XCTUnwrap(controller.presentationController?.containerView)
        let blur = try XCTUnwrap(container.subviews.compactMap { $0 as? UIVisualEffectView }.first)

        // Once the zoom and fade finish, the sheet rests opaque and at full size,
        // directly in the container again.
        XCTAssertTrue(controller.view.superview === container)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertTrue(controller.view.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(controller.view.frame, controller.presentationController?.frameOfPresentedViewInContainerView)
        XCTAssertEqual(container.subviews.count, 3, "Only the blur, the dimming, and the sheet remain.")
        XCTAssertEqual(blurRadius(of: blur), 10, accuracy: 0.5)

        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)
        XCTAssertTrue(sheetLayer.allowsGroupOpacity)
        XCTAssertFalse(sheetLayer.shouldRasterize, "Group opacity must not enable rasterization.")
        XCTAssertFalse(controller.presentationContentView.layer.shouldRasterize)
        try assertLinearDismissalAnimation(on: controller.view.layer, forKey: "opacity")
        if !UIAccessibility.isReduceMotionEnabled {
            try assertLinearDismissalAnimation(on: controller.view.layer, forKey: "transform")
        }
        await dismissal.value
        XCTAssertNil(blur.superview)
        XCTAssertNil(controller.view.window)
        XCTAssertEqual(sheetLayer.allowsGroupOpacity, originalGroupOpacity)
        XCTAssertFalse(sheetLayer.shouldRasterize)
    }

    @MainActor
    func testFullScreenPresentationAnimationLeavesOnlyTheFlowBehind() async throws {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        controller.loadViewIfNeeded()
        let background = controller.presentationBackgroundView
        let backgroundColor = background.backgroundColor
        let contentLayer = controller.presentationContentView.layer
        let originalGroupOpacity = contentLayer.allowsGroupOpacity
        let host = try ModalHost()
        defer { host.close() }
        // Exercise the compact presentation even on an unfolded Duo or iPad.
        if #available(iOS 17.0, *) {
            host.window.traitOverrides.horizontalSizeClass = .compact
        }
        let presentation = Task { await host.present(controller, forcingFullScreen: false, animated: true) }
        try await waitForModalAnimation(controller)
        let container = try XCTUnwrap(controller.view.superview)

        // The full-screen background keeps covering the viewport while only the content scales.
        // The same three views remain throughout; no overflow fill or temporary wrapper is needed.
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)
        XCTAssertEqual(container.subviews.count, 3)
        XCTAssertEqual(controller.presentationContentView.bounds, controller.view.bounds)
        XCTAssertFalse(controller.presentationContentView.layer.allowsGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize, "Arrival keeps the view hierarchy live.")
        XCTAssertFalse(controller.view.layer.shouldRasterize)
        XCTAssertTrue(controller.view.subviews.first === background)
        XCTAssertTrue(background.superview === controller.presentationContentView.superview)
        XCTAssertFalse(background.isUserInteractionEnabled)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertEqual(background.transform, .identity)
        XCTAssertEqual(background.layer.cornerRadius, 0)
        let arrivingBackground = try XCTUnwrap(background.layer.presentation())
        XCTAssertGreaterThan(arrivingBackground.opacity, 0)
        XCTAssertLessThan(arrivingBackground.opacity, 1)
        XCTAssertEqual(arrivingBackground.transform.m11, 1)
        XCTAssertEqual(arrivingBackground.frame, controller.view.bounds)
        XCTAssertEqual(background.backgroundColor, backgroundColor)
        let arrivingContent = try XCTUnwrap(controller.presentationContentView.layer.presentation())
        XCTAssertGreaterThan(arrivingContent.opacity, 0)
        XCTAssertLessThan(arrivingContent.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertLessThan(arrivingContent.transform.m11, 1)
            XCTAssertGreaterThan(arrivingContent.transform.m11, 0.9)
        } else {
            XCTAssertEqual(arrivingContent.transform.m11, 1)
        }
        let page: WelcomePageContentView = try XCTUnwrap(descendants(controller.view)
            .compactMap { $0 as? WelcomePageContentView }.first)
        XCTAssertEqual(page.backgroundColor?.cgColor.alpha ?? 0, 0,
                       "A scaled page must not draw a second, smaller background rectangle.")
        await presentation.value

        // The blurred, dimmed app stays behind the settled flow, as it does behind a sheet.
        XCTAssertTrue(controller.presentationController is WelcomeSheetPresentationController)
        let blur = try XCTUnwrap(container.subviews.compactMap { $0 as? UIVisualEffectView }.first)
        XCTAssertEqual(blurRadius(of: blur), 10, accuracy: 0.5)
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.presentationContentView.transform, .identity)
        XCTAssertEqual(controller.presentationContentView.alpha, 1)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)
        XCTAssertEqual(background.backgroundColor, backgroundColor)
        XCTAssertEqual(background.alpha, 1)
        XCTAssertTrue(controller.view.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(container.subviews.count, 3)
        XCTAssertNotNil(host.presenter.view.window, "The app's view stays beneath the full-screen flow.")

        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)
        XCTAssertTrue(contentLayer.allowsGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize, "Group opacity must not enable rasterization.")
        XCTAssertFalse(controller.view.layer.shouldRasterize)
        XCTAssertFalse(background.layer.shouldRasterize)
        XCTAssertTrue(controller.view.superview === container)
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)
        XCTAssertEqual(container.subviews.count, 3)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertEqual(background.transform, .identity)
        let departingBackground = try XCTUnwrap(background.layer.presentation())
        XCTAssertGreaterThan(departingBackground.opacity, 0)
        XCTAssertLessThan(departingBackground.opacity, 1)
        XCTAssertEqual(departingBackground.transform.m11, 1)
        XCTAssertEqual(departingBackground.frame, controller.view.bounds)
        XCTAssertEqual(background.backgroundColor, backgroundColor)
        try assertLinearDismissalAnimation(on: background.layer, forKey: "opacity")
        try assertLinearDismissalAnimation(on: controller.presentationContentView.layer, forKey: "opacity")
        if !UIAccessibility.isReduceMotionEnabled {
            try assertLinearDismissalAnimation(on: controller.presentationContentView.layer, forKey: "transform")
        }
        let departingContent = try XCTUnwrap(controller.presentationContentView.layer.presentation())
        XCTAssertGreaterThan(departingContent.opacity, 0)
        XCTAssertLessThan(departingContent.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertLessThan(departingContent.transform.m11, 1)
            XCTAssertGreaterThan(departingContent.transform.m11, 0.9)
        } else {
            XCTAssertEqual(departingContent.transform.m11, 1)
        }
        await dismissal.value
        XCTAssertNil(controller.view.window)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)
        XCTAssertEqual(background.backgroundColor, backgroundColor)
        XCTAssertEqual(background.alpha, 1)
        XCTAssertEqual(controller.presentationContentView.alpha, 1)
        XCTAssertEqual(controller.presentationContentView.transform, .identity)
        XCTAssertEqual(contentLayer.allowsGroupOpacity, originalGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize)
    }

    @MainActor
    func testSystemFullScreenDismissalRestoresThePresentingViewDuringTheFade() async throws {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        let presentation = Task { await host.present(controller, forcingFullScreen: true, animated: true) }
        try await waitForModalAnimation(controller)
        let contentLayer = controller.presentationContentView.layer
        XCTAssertFalse(contentLayer.shouldRasterize, "Arrival keeps the view hierarchy live.")
        XCTAssertFalse(controller.view.layer.shouldRasterize)
        await presentation.value
        XCTAssertNil(host.presenter.view.window,
                     "The system full-screen presentation removes its presenter's view.")

        // Preserve a host's existing group opacity as well as the flow's normal ungrouped state.
        contentLayer.allowsGroupOpacity = true
        let originalGroupOpacity = contentLayer.allowsGroupOpacity
        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)
        XCTAssertTrue(contentLayer.allowsGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize, "Group opacity must not enable rasterization.")
        XCTAssertFalse(controller.view.layer.shouldRasterize)
        XCTAssertFalse(controller.presentationBackgroundView.layer.shouldRasterize)

        // The host must already be visible beneath the fading flow, not return after it disappears.
        XCTAssertNotNil(host.presenter.view.window)
        let container = try XCTUnwrap(controller.view.superview)
        XCTAssertTrue(host.presenter.view.isDescendant(of: container))
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.view.alpha, 1)

        await dismissal.value
        XCTAssertNotNil(host.presenter.view.window)
        XCTAssertNil(controller.view.window)
        XCTAssertEqual(contentLayer.allowsGroupOpacity, originalGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize)
    }

    @MainActor
    func testButtonsShareTheStandardSizeInTheBottomBar() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 390, height: 844))
        defer { host.close() }
        layout(controller)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)

        // At the top, Back and Skip are the system's standard size, with a 44-point touch target,
        // and the primary button is large.
        XCTAssertEqual(back.configuration?.buttonSize, .medium)
        XCTAssertEqual(skip.frame.height, 44, accuracy: 0.5)
        XCTAssertEqual(back.frame.height, 44, accuracy: 0.5)
        XCTAssertEqual(primary.configuration?.buttonSize, .large)

        // Back's chevron is padded so its background fills the same 44 points as Skip's.
        let natural = back.sizeThatFits(CGSize(width: 1000, height: 1000))
        XCTAssertEqual(natural.height, 44, accuracy: 1)
        XCTAssertEqual(natural.width, 44, accuracy: 1)

        // In the bottom bar the primary button drops to the standard size and matches Skip's
        // height, so the row stays short.
        host.container.traitOverrides.verticalSizeClass = .compact
        host.container.updateTraitsIfNeeded()
        controller.view.frame.size = CGSize(width: 844, height: 390)
        layout(controller)
        XCTAssertEqual(primary.configuration?.buttonSize, .medium)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertEqual(primaryFrame.height, skip.frame.height, accuracy: 0.5)
        XCTAssertEqual(primaryFrame.midY, skip.frame.midY, accuracy: 0.5)
    }

    @MainActor
    func testPrimaryButtonKeepsItsMarginAboveTheHomeIndicatorOnAPhone() async throws {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller, forcingFullScreen: false)
        layout(controller)
        #if compiler(>=6.4)
        if #available(iOS 27.1, *), controller.traitCollection.verticalBarEdge != .unspecified {
            throw XCTSkip("Vertical-bar displays have their own footer spacing test.")
        }
        #endif
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let frame = primary.convert(primary.bounds, to: controller.view)
        let bottomInset = controller.view.safeAreaInsets.bottom
        guard bottomInset > 0 else {
            throw XCTSkip("This display has no home-indicator inset.")
        }
        XCTAssertEqual(frame.maxY, controller.view.bounds.maxY - bottomInset - 24, accuracy: 0.5)
    }

    @MainActor
    func testPrimaryButtonSitsNearerTheEdgeOnAScreenWithoutAHomeIndicator() throws {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 320, height: 568))
        defer { host.close() }
        layout(controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let frame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertEqual(controller.view.safeAreaInsets.bottom, 0)
        XCTAssertEqual(frame.maxY, controller.view.bounds.maxY - 16, accuracy: 0.5)
    }

    @MainActor
    func testVerticalGutterKeepsPrimaryAndBackNearTheBottom() async throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.1, *) else { throw XCTSkip("Vertical system bars need iOS 27.1.") }
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("last")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)

        // UIKit computes this property from the actual display; there is no trait override for it.
        // Run on a portrait display with a vertical system bar, such as the folded iPhone Duo.
        let edge = controller.traitCollection.verticalBarEdge
        guard edge != .unspecified, controller.traitCollection.verticalSizeClass != .compact else {
            throw XCTSkip("This display does not currently have a vertical system bar.")
        }
        let isRightToLeft = controller.view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let barIsOnLeft = edge == .leading ? !isRightToLeft : isRightToLeft
        let inset = barIsOnLeft ? controller.view.safeAreaInsets.left : controller.view.safeAreaInsets.right
        guard inset >= 44 else { throw XCTSkip("The system bar leaves no active button gutter.") }

        try tap("welcome.primary", in: controller)
        for _ in 0..<30 {
            if controller.currentPageID == "last" { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(controller.currentPageID, "last")
        let back = try navigationButton("welcome.back", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)

        // Use the display's real direction so its physical safe area and computed bar edge agree.
        // A local direction override cannot move the system's bar to the opposite screen edge.
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        let geometry = "Bounds: \(controller.view.bounds), safe area: \(controller.view.safeAreaInsets)"
        XCTAssertTrue(isShown(back))
        XCTAssertEqual(back.frame.midY, primaryFrame.midY, accuracy: 0.5, geometry)
        // The side gutter leaves a fixed 24-point gap below the primary button.
        XCTAssertEqual(controller.view.bounds.maxY - primaryFrame.maxY, 24, accuracy: 0.5, geometry)
        #else
        throw XCTSkip("Vertical system bars need an iOS 27.1 SDK.")
        #endif
    }

    @MainActor
    func testDuoLandscapeKeepsContentClearOfTheCameraAndControlBar() async throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.1, *) else { throw XCTSkip("Camera occlusions need iOS 27.1.") }
        let choices = (0..<12).map {
            WelcomeOption(id: .init(rawValue: "choice\($0)"), title: "Choice \($0 + 1)")
        }
        let finalPage = try XCTUnwrap(ExampleWelcome.pages().last)
        let controller = WelcomeViewController(pages: [
            informationPage("first"), optionsPage("tall", choices: choices), finalPage
        ], appearance: ExampleWelcome.appearance(), entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)

        // These display properties come from UIKit rather than trait overrides. Run on
        // the folded Duo in either landscape orientation to cover both control-bar edges.
        guard controller.traitCollection.verticalSizeClass == .compact,
              controller.traitCollection.verticalBarEdge != .unspecified else {
            throw XCTSkip("This display does not currently have a compact vertical-bar layout.")
        }
        let bounds = controller.view.bounds
        let safeBounds = bounds.inset(by: controller.view.safeAreaInsets)
        let camera = controller.view.reservedRegions(kind: .occlusion).map(\.frame)
            .filter { $0.minX < safeBounds.minX || $0.maxX > safeBounds.maxX }
            .min { $0.width < $1.width }
        guard let camera else {
            throw XCTSkip("The display has no camera beside its compact control row.")
        }
        let barIsAtTop = camera.midY < bounds.midY

        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let bar = try XCTUnwrap(primary.superview)
        let background: UIVisualEffectView = try find("welcome.footer.background", in: controller.view)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        let barFrame = bar.convert(bar.bounds, to: controller.view)
        for control in [back, skip, primary, progress] {
            let frame = control.convert(control.bounds, to: controller.view)
            if barIsAtTop {
                XCTAssertLessThan(frame.maxY, bounds.midY)
            } else {
                XCTAssertGreaterThan(frame.minY, bounds.midY)
            }
            XCTAssertEqual(frame.midY, primaryFrame.midY, accuracy: 0.5)
        }
        if barIsAtTop {
            XCTAssertEqual(barFrame.minY, bounds.minY, accuracy: 0.5)
            XCTAssertLessThan(barFrame.maxY, bounds.midY)
        } else {
            XCTAssertEqual(barFrame.maxY, bounds.maxY, accuracy: 0.5)
            XCTAssertGreaterThan(barFrame.minY, bounds.midY)
        }
        XCTAssertLessThan(barFrame.height, bounds.height / 2,
                         "The control bar must not cover the rest of the screen.")
        XCTAssertEqual(background.frame, bar.bounds)
        XCTAssertNil(background.effect)

        try tap("welcome.primary", in: controller)
        for _ in 0..<30 {
            if controller.currentPageID == "tall" { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(controller.currentPageID, "tall")
        let tallScroll: UIScrollView = try find("welcome.content.tall", in: controller.view)
        XCTAssertGreaterThan(tallScroll.contentSize.height, tallScroll.bounds.height)
        if barIsAtTop {
            // The beginning starts below a top bar, then passes beneath it while scrolling.
            XCTAssertNil(background.effect)
            tallScroll.contentOffset.y = 64
            XCTAssertNotNil(background.effect)
            tallScroll.contentOffset.y = 0
            XCTAssertNil(background.effect)
        } else {
            // A bottom bar covers the overflowing end until the last choice is scrolled clear.
            XCTAssertNotNil(background.effect)
            tallScroll.contentOffset.y = tallScroll.contentSize.height - tallScroll.bounds.height
            XCTAssertNil(background.effect)
            tallScroll.contentOffset.y = 0
            XCTAssertNotNil(background.effect)
        }

        try tap("welcome.primary", in: controller)
        for _ in 0..<30 {
            if controller.currentPageID == finalPage.id { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(controller.currentPageID, finalPage.id)
        let scroll: UIScrollView = try find("welcome.content.samples", in: controller.view)
        let content = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? WelcomePageContentView }
            .first { descendants($0).contains { $0 === scroll } })
        let title: UIView = try find("welcome.title.samples", in: controller.view)
        let media = try XCTUnwrap(descendants(scroll).compactMap { $0 as? SampleCardsView }.first)
        // The camera's corner is already outside the usable content's height, so it must
        // not leave a full-height margin on that side of the page in either orientation.
        let cameraIsOnLeft = camera.midX < bounds.midX
        let cameraSideInset = cameraIsOnLeft ? content.contentInsets.left : content.contentInsets.right
        XCTAssertEqual(cameraSideInset, 0, accuracy: 0.5)
        if cameraIsOnLeft {
            XCTAssertLessThan(title.convert(title.bounds, to: controller.view).minX, safeBounds.minX)
        }
        if barIsAtTop {
            XCTAssertGreaterThanOrEqual(content.contentInsets.top, barFrame.maxY)
            XCTAssertLessThan(content.contentInsets.bottom, bounds.height / 4)
        } else {
            XCTAssertGreaterThanOrEqual(content.contentInsets.bottom, bounds.maxY - barFrame.minY)
            XCTAssertLessThan(content.contentInsets.top, bounds.height / 4)
        }
        let usableTop = barIsAtTop ? barFrame.maxY : safeBounds.minY
        let usableBottom = barIsAtTop ? safeBounds.maxY : barFrame.minY
        let titleFrame = title.convert(title.bounds, to: controller.view)
        let mediaFrame = media.convert(media.contentBounds, to: controller.view)
        for frame in [titleFrame, mediaFrame] {
            XCTAssertGreaterThanOrEqual(frame.minY, usableTop)
            XCTAssertLessThanOrEqual(frame.maxY, usableBottom)
        }
        XCTAssertNil(background.effect)

        // The actual example's last choice remains reachable in the space between the
        // control bar and the opposite safe-area edge.
        scroll.contentOffset.y = max(0, scroll.contentSize.height - scroll.bounds.height)
        let option: UIControl = try find("welcome.option.samples.addSamples", in: controller.view)
        let optionFrame = option.convert(option.bounds, to: controller.view)
        XCTAssertGreaterThanOrEqual(optionFrame.minY, usableTop)
        XCTAssertLessThanOrEqual(optionFrame.maxY, usableBottom)
        XCTAssertTrue(controller.view.hitTest(CGPoint(x: optionFrame.midX, y: optionFrame.midY), with: nil)?
            .isDescendant(of: option) == true)
        #else
        throw XCTSkip("Camera occlusions need an iOS 27.1 SDK.")
        #endif
    }

    @MainActor
    func testTransitioningDelegateSuppliesTheZoomAndFade() throws {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let presenter = UIViewController()
        let transitioning = try XCTUnwrap(controller.transitioningDelegate)
        let presenting = transitioning.animationController?(forPresented: controller, presenting: presenter, source: presenter)
        let dismissing = transitioning.animationController?(forDismissed: controller)
        XCTAssertNotNil(presenting)
        XCTAssertNotNil(dismissing)
        XCTAssertEqual(presenting?.transitionDuration(using: nil), 0.45)
        XCTAssertEqual(dismissing?.transitionDuration(using: nil), 1.0, "A sheet's dismissal lasts while the backdrop clears.")
    }

    // MARK: - Sheet Sizing

    @MainActor
    func testSmallPortraitSheetLeavesRoomAroundTallPagesAndTracksWindowResizing() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "tall", title: "A taller page", media: WelcomeMedia { media },
                        options: [WelcomeOption(id: "last", title: "The final choice")])
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 669, height: 951)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller, forcingFullScreen: false)
        let container = try XCTUnwrap(controller.presentationController?.containerView)

        // The presentation container inherits the simulator's real window traits independently
        // of the presenter override. Both must represent the mocked regular-width window.
        container.traitOverrides.horizontalSizeClass = .regular
        container.updateTraitsIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        func availableBounds() -> CGRect {
            container.bounds.inset(by: container.safeAreaInsets).insetBy(dx: 16, dy: 16)
        }
        XCTAssertEqual(controller.preferredContentSize.width, 540, accuracy: 0.5)
        XCTAssertEqual(controller.preferredContentSize.height, floor(availableBounds().height * 0.8), accuracy: 0.5)
        XCTAssertEqual(media.bounds.width, 476, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(media.measuredWidths.last), media.bounds.width, accuracy: 0.5)

        // A capped sheet scrolls its last choice fully above the footer instead of clipping it.
        let scroll: UIScrollView = try find("welcome.content.tall", in: controller.view)
        let option: UIControl = try find("welcome.option.tall.last", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertLessThanOrEqual(option.convert(option.bounds, to: controller.view).maxY,
                                 primary.convert(primary.bounds, to: controller.view).minY)

        // A regular-width resize can cross the small-window threshold without changing traits.
        host.window.frame.size.width = 820
        host.window.layoutIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, WelcomeAppearance().maximumContentWidth + 64, accuracy: 0.5)
        XCTAssertGreaterThan(controller.preferredContentSize.height, availableBounds().height * 0.8)

        host.window.frame.size = CGSize(width: 669, height: 880)
        host.window.layoutIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, 540, accuracy: 0.5)
        XCTAssertEqual(controller.preferredContentSize.height, floor(availableBounds().height * 0.8), accuracy: 0.5)

        // Folding back to compact width restores the full-screen presentation.
        host.presenter.traitOverrides.horizontalSizeClass = .compact
        host.presenter.updateTraitsIfNeeded()
        container.traitOverrides.horizontalSizeClass = .compact
        container.updateTraitsIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.presentationBackgroundView.layer.cornerRadius, 0)
    }

    @MainActor
    func testSmallPortraitSheetKeepsAccessibilityAndHostSizes() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let controller = WelcomeViewController(pages: [informationPage("only", media: WelcomeMedia { media })],
                                               entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 669, height: 951)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller, forcingFullScreen: false)
        let container = try XCTUnwrap(controller.presentationController?.containerView)
        container.traitOverrides.horizontalSizeClass = .regular
        container.updateTraitsIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        let smallerSize = controller.preferredContentSize

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        controller.updateTraitsIfNeeded()
        descendants(controller.view).forEach { $0.updateTraitsIfNeeded() }
        layout(controller)
        XCTAssertGreaterThan(controller.preferredContentSize.width, smallerSize.width)
        XCTAssertGreaterThan(controller.preferredContentSize.height, smallerSize.height)

        // A host's explicit size takes precedence at every text size and window size.
        controller.preferredContentSize = CGSize(width: 500, height: 800)
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        descendants(controller.view).forEach { $0.updateTraitsIfNeeded() }
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize, CGSize(width: 500, height: 800))
    }

    @MainActor
    func testAutomaticSheetMeasuresPagesAtTheWidthTheWindowCanGrant() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let media = LifecycleMediaView()
        let controller = WelcomeViewController(pages: [informationPage("only", media: WelcomeMedia { media })],
                                               entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 500, height: 951)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller, forcingFullScreen: false)
        let container = try XCTUnwrap(controller.presentationController?.containerView)
        container.traitOverrides.horizontalSizeClass = .regular
        container.updateTraitsIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        let available = container.bounds.inset(by: container.safeAreaInsets).insetBy(dx: 16, dy: 16)
        XCTAssertEqual(controller.preferredContentSize.width, available.width, accuracy: 0.5)
        XCTAssertEqual(media.bounds.width, available.width - 64, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(media.measuredWidths.last), media.bounds.width, accuracy: 0.5)
    }

    @MainActor
    func testSheetSizeFitsTheTallestPageExactly() async throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Overriding the presenting controller's size class needs iOS 17.")
        }
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 300 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            informationPage("short"),
            WelcomePage(id: "tall", title: "A taller page", body: "With media, a body, and options.",
                        media: media, options: [
                            WelcomeOption(id: "one", title: "First option"),
                            WelcomeOption(id: "two", title: "Second option")
                        ])
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 820, height: 1180)
        await host.present(controller, forcingFullScreen: false)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()

        // The sheet is as wide as the content and its margins, and exactly as tall as the tallest
        // page needs between the controls, so nothing scrolls where the screen allows that height.
        let size = controller.preferredContentSize
        XCTAssertEqual(size.width, WelcomeAppearance().maximumContentWidth + 64, accuracy: 0.5)
        controller.view.frame.size = size
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.tall", in: controller.view)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 1)

        // And no taller than needed: the content ends one padding plus the 4-point clearance
        // above the footer, rather than floating up into spare room.
        let page = try XCTUnwrap(scroll.superview as? WelcomePageContentView)
        XCTAssertEqual(page.contentDepthBeneathControls, -WelcomePageContentView.scrollingPadding - 4, accuracy: 1)
    }

    @MainActor
    func testSheetSizeNeverShrinksBelowTheSystemDefault() {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        controller.loadViewIfNeeded()

        XCTAssertEqual(controller.preferredContentSize.height, 620)
        XCTAssertGreaterThanOrEqual(controller.preferredContentSize.width, 540)
    }

    @MainActor
    func testHostPreferredContentSizeTakesPrecedence() {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        controller.preferredContentSize = CGSize(width: 700, height: 900)
        controller.loadViewIfNeeded()

        XCTAssertEqual(controller.preferredContentSize, CGSize(width: 700, height: 900))
    }

    @MainActor
    func testSheetSizeGrowsWithTheTextSize() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Trait overrides need iOS 17.")
        }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "wordy", title: "A title that wraps onto more lines as the text grows",
                        body: .plain(String(repeating: "Body text that wraps across the page. ", count: 40)),
                        options: [WelcomeOption(id: "one", title: "An option")])
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        let standardHeight = controller.preferredContentSize.height
        XCTAssertGreaterThan(standardHeight, 620)

        setContentSizeCategory(.accessibilityLarge, on: controller, in: host)
        layout(controller)

        XCTAssertGreaterThan(controller.preferredContentSize.height, standardHeight)
    }

    // MARK: - Navigation Row Reclaim

    @MainActor
    func testSheetGoesWideWithSideBySidePagesOnAShortScreen() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 200 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "A page with media", body: "And a body beneath it.", media: media),
            informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 820, height: 1180)
        let screenHeight = host.window.bounds.height
        await host.present(controller, forcingFullScreen: false)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let title: UIView = try find("welcome.title.first", in: controller.view)
        func frame(_ view: UIView) -> CGRect { view.convert(view.bounds, to: controller.view) }

        // On a tall screen the sheet is as wide as the content, with the media above the text.
        let stackedWidth = controller.preferredContentSize.width
        XCTAssertLessThan(stackedWidth, 736)
        XCTAssertLessThanOrEqual(frame(mediaView).maxY, frame(title).minY)

        // A screen shorter than 800 points can't fit a tall sheet, so the sheet goes wide and the
        // media moves beside the text, while Back stays at the top and the primary button below.
        host.window.frame.size.height = 700
        host.window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, 736)
        XCTAssertGreaterThanOrEqual(frame(mediaView).minX, frame(title).maxX)

        // The text and media sit one gap apart as a pair centered in the page.
        XCTAssertEqual(frame(title).minX, controller.view.bounds.width - frame(mediaView).maxX, accuracy: 1)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertEqual(min(back.frame.minY, skip.frame.minY), controller.view.safeAreaInsets.top + 24, accuracy: 0.5)
        XCTAssertEqual(back.frame.minX, 24, accuracy: 0.5)
        XCTAssertGreaterThan(frame(primary).minY, frame(mediaView).maxY)

        // A tall screen again restores the stacked sheet.
        host.window.frame.size.height = screenHeight
        host.window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, stackedWidth)
        XCTAssertLessThanOrEqual(frame(mediaView).maxY, frame(title).minY)
    }

    @MainActor
    func testHostSizedSheetStaysStackedOnAShortScreen() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 200 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "A page with media", body: "And a body beneath it.", media: media)
        ], entrance: nil)
        controller.preferredContentSize = CGSize(width: 700, height: 500)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size.height = 700
        await host.present(controller, forcingFullScreen: false)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()
        layout(controller)

        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let title: UIView = try find("welcome.title.first", in: controller.view)
        XCTAssertEqual(controller.preferredContentSize, CGSize(width: 700, height: 500))
        XCTAssertLessThanOrEqual(mediaView.convert(mediaView.bounds, to: controller.view).maxY,
                                 title.convert(title.bounds, to: controller.view).minY)
    }

    @MainActor
    func testStackedMediaKeepsTheFullWidthUnlessItAsksForLess() throws {
        let fullWidth = LifecycleMediaView()
        let narrow = LifecycleMediaView()
        narrow.width = { _ in 200 }
        let controller = WelcomeViewController(pages: [
            informationPage("full", media: WelcomeMedia { fullWidth }),
            informationPage("narrow", media: WelcomeMedia { narrow })
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // Media takes the page's width by default, so it can place its own content; media that
        // asks for less sits at the leading edge, aligned with the text.
        let fullScroll: UIScrollView = try find("welcome.content.full", in: controller.view)
        let fullTitle: UIView = try find("welcome.title.full", in: controller.view)
        let fullFrame = fullWidth.convert(fullWidth.bounds, to: fullScroll)
        let fullTitleFrame = fullTitle.convert(fullTitle.bounds, to: fullScroll)
        XCTAssertEqual(fullFrame.minX, fullTitleFrame.minX, accuracy: 0.5)
        XCTAssertEqual(fullFrame.width, fullTitleFrame.width, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(fullWidth.measuredWidths.last), fullTitleFrame.width, accuracy: 0.5)

        let narrowScroll: UIScrollView = try find("welcome.content.narrow", in: controller.view)
        let narrowTitle: UIView = try find("welcome.title.narrow", in: controller.view)
        let narrowFrame = narrow.convert(narrow.bounds, to: narrowScroll)
        let narrowTitleFrame = narrowTitle.convert(narrowTitle.bounds, to: narrowScroll)
        XCTAssertEqual(narrowFrame.width, 200, accuracy: 0.5)
        XCTAssertEqual(narrowFrame.minX, narrowTitleFrame.minX, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(narrow.measuredWidths.last), 200, accuracy: 0.5)
    }

    @MainActor
    func testPrimaryButtonTitleStaysCenteredAfterRotatingFromLandscape() async throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("Rotating the scene needs iOS 16.") }
        let host = try ModalHost()
        defer { host.close() }
        let scene = try XCTUnwrap(host.window.windowScene)
        guard await rotate(scene, toLandscape: true, window: host.window) else {
            throw XCTSkip("The host didn't rotate to landscape.")
        }

        // Starting in landscape lays the button out at the bottom bar's narrower width.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        await host.present(controller)
        try await Task.sleep(nanoseconds: 500_000_000)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let title = try XCTUnwrap(primary.titleLabel)
        XCTAssertEqual(title.frame.midX, primary.bounds.midX, accuracy: 1)

        // Rotating to portrait widens the button, and its title must move to the new center.
        // The device stays in portrait for the tests that follow.
        let restored = await rotate(scene, toLandscape: false, window: host.window)
        XCTAssertTrue(restored, "The host didn't rotate back to portrait.")
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(title.frame.midX, primary.bounds.midX, accuracy: 1)
    }

    /// Rotates the scene and waits for its window to follow.
    /// - Returns: Whether the window reached the orientation within a few seconds.
    @available(iOS 16.0, *)
    @MainActor
    private func rotate(_ scene: UIWindowScene, toLandscape landscape: Bool, window: UIWindow) async -> Bool {
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeLeft : .portrait))
        for _ in 0..<30 {
            if (window.bounds.width > window.bounds.height) == landscape { return true }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return (window.bounds.width > window.bounds.height) == landscape
    }

    /// A sheet whose single page only fits if the page may use the navigation row's height.
    @available(iOS 17.0, *)
    @MainActor
    private func presentTightSheet(mediaWidth: CGFloat) async throws -> (ModalHost, WelcomeViewController) {
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 300 }
            view.width = { min(mediaWidth, $0) }
            return view
        }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "A page with media", body: "And a body beneath it.", media: media),
            informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        host.window.frame.size = CGSize(width: 820, height: 1180)
        await host.present(controller, forcingFullScreen: false)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()
        layout(controller)

        // The row's reserve is everything above the content: the row and its gap, clear of the safe area.
        let back = try navigationButton("welcome.back", in: controller)
        let reserve = back.frame.maxY + 8 - controller.view.safeAreaInsets.top
        var size = controller.preferredContentSize
        size.height -= reserve
        controller.view.frame.size = size
        layout(controller)
        return (host, controller)
    }

    @MainActor
    func testPageUsesTheNavigationRowWhenItsMediaClearsBackAndSkip() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let (host, controller) = try await presentTightSheet(mediaWidth: 200)
        defer { host.close() }
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let media = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)

        // Narrow media rises into the row, clear of Skip, while Back is hidden on this first
        // page, so the page fits without scrolling and ends at the footer's edge.
        let mediaFrame = media.convert(media.bounds, to: controller.view)
        XCTAssertEqual(back.alpha, 0)
        XCTAssertLessThan(mediaFrame.minY, back.frame.maxY)
        let page = try XCTUnwrap(scroll.superview as? WelcomePageContentView)
        XCTAssertEqual(page.contentDepthBeneathControls, 0, accuracy: 0.5)
        XCTAssertFalse(mediaFrame.intersects(skip.frame))
        XCTAssertLessThanOrEqual(scroll.contentSize.height, scroll.bounds.height + 0.5)
    }

    @MainActor
    func testPageKeepsTheNavigationRowWhenItsMediaWouldMeetBackOrSkip() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let (host, controller) = try await presentTightSheet(mediaWidth: .greatestFiniteMagnitude)
        defer { host.close() }
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let media = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let back = try navigationButton("welcome.back", in: controller)

        // Full-width media would run into the buttons, so the page stays below the row and scrolls.
        let mediaFrame = media.convert(media.bounds, to: controller.view)
        XCTAssertGreaterThanOrEqual(mediaFrame.minY, back.frame.maxY)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
    }

    @MainActor
    func testExampleFinalPageUsesEmptyMediaMarginsToKeepItsOptionAboveTheFooter() throws {
        let page = try XCTUnwrap(ExampleWelcome.pages().last)
        let content = WelcomePageContentView(page: page, appearance: ExampleWelcome.appearance()) { _, _ in }
        content.contentInsets = UIEdgeInsets(top: 76, left: 0, bottom: 112, right: 0)
        content.footerTop = 536
        content.navigationReserve = 76
        let back = CGRect(x: 24, y: 24, width: 44, height: 44)
        content.navigationObstacles = [back]
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 540, height: 644))
        defer { host.close() }
        layout(controller)

        let media = try XCTUnwrap(descendants(content).compactMap { $0 as? SampleCardsView }.first)
        let scroll: UIScrollView = try find("welcome.content.samples", in: content)
        let option: UIControl = try find("welcome.option.samples.addSamples", in: content)

        // The fan occupies only the center of its full-width view. Back may overlap an empty
        // margin, but must remain clear of the cards themselves at the initial scroll position.
        XCTAssertTrue(media.convert(media.bounds, to: content).intersects(back))
        XCTAssertGreaterThan(media.convert(media.bounds, to: content).minY, 24,
                             "The final page derives its top gap from the content ending at the footer.")
        XCTAssertFalse(media.contentBounds.isEmpty)
        XCTAssertFalse(media.convert(media.contentBounds, to: content).intersects(back))
        XCTAssertEqual(scroll.contentOffset, .zero)
        XCTAssertLessThanOrEqual(scroll.contentSize.height, scroll.bounds.height + 0.5)
        XCTAssertEqual(content.contentDepthBeneathControls, 0, accuracy: 0.5)

        let optionFrame = option.convert(option.bounds, to: content)
        XCTAssertGreaterThanOrEqual(optionFrame.minY, 0)
        XCTAssertEqual(optionFrame.maxY, 536, accuracy: 0.5)

        // The composition may start level with Back, but must not rise above its row even
        // when the cards themselves would still fit beside the button.
        let contentHeight = optionFrame.maxY - media.convert(media.bounds, to: content).minY
        let alignedFooterTop = contentHeight + back.minY
        content.footerTop = alignedFooterTop
        content.contentInsets.bottom = content.bounds.maxY - alignedFooterTop + 4
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, back.minY, accuracy: 0.5)
        XCTAssertEqual(option.convert(option.bounds, to: content).maxY, alignedFooterTop, accuracy: 0.5)
        XCTAssertEqual(content.contentDepthBeneathControls, 0, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        let occupiedBounds = media.convert(media.contentBounds, to: content)
        XCTAssertFalse(occupiedBounds.offsetBy(dx: 0, dy: -1).intersects(back))

        content.footerTop = alignedFooterTop - 1
        content.contentInsets.bottom += 1
        layout(controller)
        XCTAssertGreaterThanOrEqual(media.convert(media.bounds, to: content).minY, back.maxY)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertEqual(scroll.contentOffset, .zero)
    }

    @MainActor
    func testOverflowingPageKeepsRegularScrollingWhenContentWouldStartAboveSafeTop() throws {
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let page = WelcomePage(id: "tall", title: "Choose how to begin", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.contentInsets = UIEdgeInsets(top: 8, left: 0, bottom: 100, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.tall", in: content)
        let originalHeight = scroll.contentSize.height
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 32, accuracy: 0.5)

        // Even with a clear top, aligning this tall page to the footer would put it above
        // the safe edge, so it keeps its regular scrolling layout.
        content.navigationReserve = 8
        content.navigationObstacles = []
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 32, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, originalHeight, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // The bottom padding still lets the final choice scroll fully clear of the footer.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let option: UIControl = try find("welcome.option.tall.last", in: content)
        let optionFrame = option.convert(option.bounds, to: content)
        let visibleBounds = content.bounds.inset(by: content.contentInsets)
        XCTAssertTrue(visibleBounds.contains(optionFrame))
        XCTAssertEqual(visibleBounds.maxY - optionFrame.maxY, WelcomePageContentView.scrollingPadding, accuracy: 0.5)
    }

    @MainActor
    func testPageWithoutTopNavigationKeepsThirtyTwoPointsAboveItsContent() throws {
        let media = LifecycleMediaView()
        media.height = { _ in 100 }
        let page = WelcomePage(id: "gutter", title: "Choose how to begin", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.contentInsets = UIEdgeInsets(top: 8, left: 0, bottom: 100, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 1000))
        defer { host.close() }
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.gutter", in: content)
        let option: UIControl = try find("welcome.option.gutter.last", in: content)
        let contentHeight = option.convert(option.bounds, to: content).maxY
            - media.convert(media.bounds, to: content).minY

        // Without the gutter, this nearly fitting page uses reduced padding. With it, the
        // content keeps 32 points above it and can still end exactly at the footer's edge.
        controller.view.frame.size.height = contentHeight + content.contentInsets.bottom + 32
        layout(controller)
        XCTAssertLessThan(media.convert(media.bounds, to: content).minY, 32)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        content.navigationReserve = 8
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 32, accuracy: 0.5)
        XCTAssertEqual(content.contentDepthBeneathControls, 0, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset, .zero)

        // One point less would bring footer-aligned content too close to the top. Keep the
        // gap and scrolling instead, with the last option still fully reachable.
        controller.view.frame.size.height -= 1
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 32, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let visibleBounds = content.bounds.inset(by: content.contentInsets)
        let optionFrame = option.convert(option.bounds, to: content)
        XCTAssertTrue(visibleBounds.contains(optionFrame))
        XCTAssertGreaterThan(visibleBounds.maxY - optionFrame.maxY, 0)
    }

    @MainActor
    func testFittingPageKeepsItsBalancedPositionWhenSafeTopIsClear() throws {
        let media = LifecycleMediaView()
        media.width = { _ in 100 }
        media.height = { _ in 100 }
        let content = WelcomePageContentView(page: informationPage("short", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        content.contentInsets = UIEdgeInsets(top: 100, left: 0, bottom: 100, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 500))
        defer { host.close() }
        layout(controller)

        let scroll: UIScrollView = try find("welcome.content.short", in: content)
        let reservedTop = media.convert(media.bounds, to: content).minY
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)

        // A page that already fits keeps its balanced position, even with clear space above it.
        content.navigationReserve = 80
        content.navigationObstacles = []
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, reservedTop, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset, .zero)
    }

    // MARK: - Page Fixtures

    @MainActor
    private func informationPage(_ id: WelcomePage.ID, media: WelcomeMedia? = nil) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue), media: media)
    }

    @MainActor
    private func optionsPage(_ id: WelcomePage.ID, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue), options: choices)
    }

    // MARK: - View Interaction Helpers

    /// Checks both direct tint consumers and colors derived from the tint for a visible option.
    @MainActor
    private func assertAccent(_ expected: UIColor, for optionID: String,
                              in controller: WelcomeViewController,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        let primary: UIButton = try find("welcome.primary", in: controller.view, file: file, line: line)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view, file: file, line: line)
        let option: UIControl = try find(optionID, in: controller.view, file: file, line: line)
        let optionSwitch = try XCTUnwrap(descendants(option).compactMap { $0 as? UISwitch }.first,
                                         file: file, line: line)
        let configuration = try XCTUnwrap(primary.configuration, file: file, line: line)

        XCTAssertEqual(controller.view.tintColor, expected, file: file, line: line)
        XCTAssertEqual(primary.tintColor, expected, file: file, line: line)
        XCTAssertNil(configuration.baseBackgroundColor, file: file, line: line)
        XCTAssertEqual(configuration.background.resolvedBackgroundColor(for: primary.tintColor)
            .resolvedColor(with: primary.traitCollection), expected.resolvedColor(with: primary.traitCollection),
                       file: file, line: line)
        // The page indicator follows the title color rather than the accent.
        XCTAssertEqual(progress.currentPageIndicatorTintColor, WelcomeAppearance().titleColor, file: file, line: line)
        XCTAssertEqual(option.tintColor, expected, file: file, line: line)
        XCTAssertEqual(optionSwitch.onTintColor, expected, file: file, line: line)
        XCTAssertEqual(optionSwitch.isOn, option.isSelected, file: file, line: line)
        XCTAssertEqual(option.backgroundColor, WelcomeAppearance().secondaryBackgroundColor, file: file, line: line)
    }

    /// Checks that the current page fills the controller while its heading sits clear of the
    /// navigation controls, the footer, and the horizontal safe area.
    @MainActor
    private func assertPageContentClearsControls(_ pageID: WelcomePage.ID, in controller: WelcomeViewController,
                                                 file: StaticString = #filePath, line: UInt = #line) throws {
        let collection: UIScrollView = try find("welcome.pages", in: controller.view, file: file, line: line)
        let back = try navigationButton("welcome.back", in: controller, file: file, line: line)
        let skip = try navigationButton("welcome.skip", in: controller, file: file, line: line)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view, file: file, line: line)
        let heading: UIView = try find("welcome.title.\(pageID.rawValue)", in: controller.view,
                                        file: file, line: line)
        let safeBounds = controller.view.bounds.inset(by: controller.view.safeAreaInsets)
        let headingFrame = heading.convert(heading.bounds, to: controller.view)

        XCTAssertEqual(collection.frame, controller.view.bounds, file: file, line: line)
        XCTAssertGreaterThan(headingFrame.height, 0, file: file, line: line)
        XCTAssertGreaterThanOrEqual(headingFrame.minY, max(back.frame.maxY, skip.frame.maxY), file: file, line: line)
        XCTAssertLessThanOrEqual(headingFrame.maxY, progress.convert(progress.bounds, to: controller.view).minY,
                                 file: file, line: line)
        XCTAssertGreaterThanOrEqual(headingFrame.minX, safeBounds.minX, file: file, line: line)
        XCTAssertLessThanOrEqual(headingFrame.maxX, safeBounds.maxX, file: file, line: line)
    }

    /// Applies a host-selected text size without changing the simulator's global settings.
    @MainActor
    private func setContentSizeCategory(_ category: UIContentSizeCategory,
                                        on controller: UIViewController, in host: ViewHost) {
        if #available(iOS 17.0, *) {
            controller.traitOverrides.preferredContentSizeCategory = category
            controller.updateTraitsIfNeeded()
            for view in descendants(controller.view) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: category),
                                                      forChild: controller)
        }
    }

    @MainActor
    private func find<T: UIView>(_ identifier: String, in root: UIView,
                                file: StaticString = #filePath, line: UInt = #line) throws -> T {
        try XCTUnwrap(descendants(root).first { $0.accessibilityIdentifier == identifier } as? T,
                      "Missing \(identifier)", file: file, line: line)
    }

    @MainActor
    private func descendants(_ root: UIView) -> [UIView] {
        [root] + root.subviews.flatMap { descendants($0) }
    }

    /// Finds Back or Skip, which fade with the pages' scroll position.
    @MainActor
    private func navigationButton(_ identifier: String, in controller: WelcomeViewController,
                                  file: StaticString = #filePath, line: UInt = #line) throws -> UIButton {
        try find(identifier, in: controller.view, file: file, line: line)
    }

    /// Whether Back or Skip is fully shown, rather than hidden or partway through a fade.
    @MainActor
    private func isShown(_ button: UIButton) -> Bool {
        !button.isHidden && button.alpha > 0.99
    }

    @MainActor
    private func tap(_ identifier: String, in controller: WelcomeViewController,
                     file: StaticString = #filePath, line: UInt = #line) throws {
        let control: UIControl = try find(identifier, in: controller.view, file: file, line: line)
        control.sendActions(for: .touchUpInside)
        layout(controller)
    }

    @MainActor
    private func appear(_ controller: UIViewController) {
        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
    }

    @MainActor
    private func disappear(_ controller: UIViewController) {
        controller.beginAppearanceTransition(false, animated: false)
        controller.endAppearanceTransition()
    }

    /// Gives the controller a vertical size class, as a phone in landscape has, and lays it out.
    @MainActor
    private func setVerticalSizeClass(_ sizeClass: UIUserInterfaceSizeClass, on controller: UIViewController,
                                      in host: ViewHost) {
        if #available(iOS 17.0, *) {
            controller.traitOverrides.verticalSizeClass = sizeClass
            controller.updateTraitsIfNeeded()
            for view in descendants(controller.view) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(UITraitCollection(verticalSizeClass: sizeClass),
                                                      forChild: controller)
        }
        layout(controller)
    }

    @MainActor
    private func layout(_ controller: UIViewController) {
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        for pages in descendants(controller.view) where pages.accessibilityIdentifier == "welcome.pages" {
            pages.layoutIfNeeded()
        }
        // Width-dependent media heights are updated during the first layout pass.
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }
}

// MARK: - Delegate Fixtures

/// Records every outcome reported to the delegate, standing in for a host.
@MainActor
private final class OutcomeRecorder: WelcomeViewControllerDelegate {

    private(set) var outcomes: [WelcomeOutcome] = []

    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome) {
        outcomes.append(outcome)
    }
}

// MARK: - Media Fixtures

/// Records lifecycle calls and measured widths, standing in for a host's custom media view.
@MainActor
private final class LifecycleMediaView: UIView, WelcomeMediaView {

    var onActive: () -> Void = {}
    var onInactive: () -> Void = {}
    var height: (CGFloat) -> CGFloat = { _ in 120 }
    private(set) var isActive = false
    private(set) var measuredWidths: [CGFloat] = []

    /// The width to report above the text, or `nil` for the default of the full width.
    var width: ((CGFloat) -> CGFloat)?

    /// The size to report beside the text, or `nil` for the default of the full width.
    var size: ((CGSize) -> CGSize)?

    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        measuredWidths.append(width)
        return height(width)
    }

    func preferredWidth(fitting width: CGFloat) -> CGFloat {
        self.width?(width) ?? width
    }

    func preferredSize(fitting: CGSize) -> CGSize {
        size?(fitting) ?? CGSize(width: fitting.width, height: preferredHeight(forWidth: fitting.width))
    }

    func didBecomeActive() {
        isActive = true
        onActive()
    }

    func didResignActive() {
        isActive = false
        onInactive()
    }
}

/// Sizes its wrapped label before receiving a frame, relying on WelcomeKit's default measurement.
@MainActor
private final class FittingMediaView: UIView, WelcomeMediaView {

    let label = UILabel()

    init() {
        super.init(frame: .zero)

        label.text = "Custom media measures its own content."
        label.font = .systemFont(ofSize: 17)
        label.numberOfLines = 0
        addSubview(label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let availableWidth = max(0, size.width - 32)
        let labelSize = label.sizeThatFits(CGSize(width: availableWidth, height: .greatestFiniteMagnitude))
        return CGSize(width: size.width, height: ceil(labelSize.height) + 32)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        label.frame = bounds.insetBy(dx: 16, dy: 16)
    }
}

// MARK: - Visible Modal Test Host

/// A real, visible UIKit presentation keeps page animations asynchronous
/// and provides complete appearance transitions without timers or run-loop sleeps.
@MainActor
private final class ModalHost {

    let window: UIWindow
    let presenter = ModalHostViewController()

    /// Restores the application's key window after the temporary presentation ends.
    private weak var previousKeyWindow: UIWindow?

    init() throws {
        let windowScene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "The example must connect a window scene before modal presentation tests can run."
        )
        previousKeyWindow = windowScene.windows.first { $0.isKeyWindow }
        window = UIWindow(windowScene: windowScene)
        window.rootViewController = presenter
    }

    /// Presents the controller, covering the screen unless the test wants the controller's own
    /// adaptive presentation.
    func present(_ controller: UIViewController, forcingFullScreen: Bool = true, animated: Bool = false) async {
        if window.isHidden {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                presenter.onNextAppearance = { continuation.resume() }
                window.makeKeyAndVisible()
            }
        }
        if forcingFullScreen {
            controller.modalPresentationStyle = .fullScreen
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            presenter.present(controller, animated: animated) { continuation.resume() }
        }
    }

    func dismiss(animated: Bool = false) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            presenter.dismiss(animated: animated) { continuation.resume() }
        }
    }

    func close() {
        let shouldRestoreKeyWindow = window.isKeyWindow
        window.isHidden = true
        window.rootViewController = nil

        if shouldRestoreKeyWindow, let previousKeyWindow, !previousKeyWindow.isHidden {
            previousKeyWindow.makeKey()
        }
    }
}

@MainActor
private final class ModalHostViewController: UIViewController {

    /// Resumes the waiting test only after UIKit finishes the presenter's appearance transition.
    var onNextAppearance: (() -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        let callback = onNextAppearance
        onNextAppearance = nil
        callback?()
    }
}

// MARK: - Containment Test Host

/// Lays out a child controller in a hidden window so tests can drive appearance and scrolling explicitly.
@MainActor
private final class ViewHost {

    let window: UIWindow
    let container = UIViewController()
    let controller: UIViewController

    init(_ controller: UIViewController, size: CGSize = CGSize(width: 390, height: 844),
         tintColor: UIColor? = nil, attachesToWindow: Bool = false) {
        self.controller = controller
        window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.tintColor = tintColor
        window.rootViewController = container

        // Complete containment without showing the window or starting automatic appearance transitions.
        container.loadViewIfNeeded()
        container.view.frame = window.bounds
        if (tintColor != nil || attachesToWindow) && container.view.superview == nil {
            // A hidden root controller is not always installed automatically. Tint and trait
            // propagation require a real window hierarchy while preserving synchronous page navigation.
            window.addSubview(container.view)
        }
        container.addChild(controller)
        controller.loadViewIfNeeded()
        container.view.addSubview(controller.view)
        controller.view.frame = container.view.bounds
        controller.didMove(toParent: container)

        // Resolve the container first, then the page's width-dependent media layout.
        container.view.setNeedsLayout()
        container.view.layoutIfNeeded()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    func close() {
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        window.rootViewController = nil
    }
}

