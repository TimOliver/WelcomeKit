import UIKit
import XCTest
@testable import WelcomeKit

/// Page navigation, outcomes, and the media lifecycle across interrupted transitions.
final class WelcomeNavigationTests: XCTestCase {

    // MARK: - Outcomes

    @MainActor
    func testRenderedAnswersSurviveNavigationAcrossOptionPages() throws {
        // Host a flow that alternates option pages with information pages.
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

        // The first page shows Skip but not Back.
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertFalse(isShown(back))
        XCTAssertTrue(isShown(skip))

        // Toggling options by touch and by VoiceOver updates them without reporting an outcome.
        let initialSync: UIControl = try find("welcome.option.preferences.sync", in: controller.view)
        XCTAssertTrue(initialSync.isSelected)
        initialSync.sendActions(for: .touchUpInside)
        XCTAssertFalse(initialSync.isSelected)
        let samples: UIControl = try find("welcome.option.preferences.samples", in: controller.view)
        XCTAssertFalse(samples.isSelected)
        XCTAssertTrue(samples.accessibilityActivate())
        XCTAssertTrue(samples.isSelected)
        XCTAssertTrue(samples.accessibilityTraits.contains(.selected))

        // VoiceOver announces the selection and hint itself, in the user's language.
        XCTAssertNil(samples.accessibilityValue)
        XCTAssertNil(samples.accessibilityHint)
        XCTAssertTrue(recorder.outcomes.isEmpty)

        // Continue walks forward to the last page, selecting an option on the way.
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

        // Only the final Continue on the last page reports an outcome.
        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        XCTAssertTrue(recorder.outcomes.isEmpty)
        try tap("welcome.primary", in: controller)

        // The outcome carries every answer, and the controller stays where the host put it.
        XCTAssertEqual(recorder.outcomes, [.completed(WelcomeAnswers(values: [
            "sync": false, "samples": false, "analytics": true
        ]))])
        XCTAssertTrue(controller.parent === host.container)
        XCTAssertTrue(controller.view.superview === host.container.view)

        // Once finished, the flow ignores further swipes and taps and reports nothing more.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        XCTAssertFalse(pages.isUserInteractionEnabled)
        let primary = try primaryButton(in: controller)
        XCTAssertFalse(primary.isEnabled)
        XCTAssertFalse(back.isEnabled)
        primary.sendActions(for: .touchUpInside)
        back.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.currentPageID, "finish")
        XCTAssertEqual(recorder.outcomes.count, 1)
    }

    @MainActor
    func testSkipDiscardsPendingEditsAndReportsOneOutcome() throws {
        // Host a two-page flow whose first page has an option.
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            optionsPage("privacy", choices: [WelcomeOption(id: "analytics", title: "Analytics")]),
            informationPage("finish")
        ])
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }

        // Find the option and Skip, which starts out enabled.
        let option: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertTrue(skip.isEnabled)

        // Skipping after an edit reports a plain skip, then disables Skip.
        option.sendActions(for: .touchUpInside)
        XCTAssertTrue(option.isSelected)
        XCTAssertTrue(recorder.outcomes.isEmpty)
        try tap("welcome.skip", in: controller)
        XCTAssertEqual(recorder.outcomes, [.skipped])
        XCTAssertTrue(controller.parent === host.container)
        XCTAssertFalse(skip.isEnabled)

        // Later taps neither move the flow nor report a second outcome.
        try tap("welcome.primary", in: controller)
        try tap("welcome.skip", in: controller)
        XCTAssertEqual(controller.currentPageID, "privacy")
        XCTAssertEqual(recorder.outcomes, [.skipped])
    }

    @MainActor
    func testSinglePageUsesHostStringsAndLeavesModalDismissalToTheHost() async throws {
        // Present a single-page flow modally with custom button titles.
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

        // Find the primary button and page indicator.
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)

        // The only page is both the first and the last, so neither Back nor Skip applies.
        XCTAssertFalse(isShown(try navigationButton("welcome.back", in: controller)))
        XCTAssertFalse(isShown(try navigationButton("welcome.skip", in: controller)))
        XCTAssertEqual(primary.text, "Start Exploring")
        XCTAssertEqual(progress.numberOfPages, 1)
        XCTAssertEqual(progress.currentPage, 0)
        XCTAssertTrue(controller.isModalInPresentation)

        // Finishing the flow reports completion.
        primary.sendActions(for: .touchUpInside)

        // The flow stays presented and disabled until the host dismisses it.
        XCTAssertEqual(recorder.outcomes, [.completed(WelcomeAnswers(values: [:]))])
        XCTAssertTrue(host.presenter.presentedViewController === controller)
        XCTAssertFalse(controller.isBeingDismissed)
        XCTAssertFalse(primary.isEnabled)
        await host.dismiss()
    }

    // MARK: - Page Lifecycle & Interrupted Transitions

    @MainActor
    func testMediaActivatesOnlyWhenVisibleAndSettledAndBalancesLifecycleCalls() throws {
        // Each page's media records when it becomes active or inactive.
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

        // Media isn't created until the view loads, and stays inactive until the flow appears.
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media("first")),
            informationPage("second", media: media("second"))
        ])
        XCTAssertEqual(createdMedia, 0)
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        XCTAssertGreaterThan(createdMedia, 0)
        XCTAssertTrue(events.isEmpty)

        // Appearing and settling activates the first page's media.
        appear(controller)
        collection.scrollViewDidEndDecelerating(collection)
        XCTAssertEqual(events, ["active:first"])

        // Starting a drag deactivates it.
        collection.scrollViewWillBeginDragging(collection)
        collection.setContentOffset(CGPoint(x: collection.bounds.width * 0.4, y: 0), animated: false)
        layout(controller)
        XCTAssertEqual(events, ["active:first", "inactive:first"])

        // Settling on the second page activates its media once, even with a repeated callback.
        collection.setContentOffset(CGPoint(x: collection.bounds.width, y: 0), animated: false)
        layout(controller)
        collection.scrollViewDidEndDecelerating(collection)
        collection.scrollViewDidEndDecelerating(collection)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(events, ["active:first", "inactive:first", "active:second"])

        // Disappearing and reappearing deactivates and reactivates the visible media.
        disappear(controller)
        XCTAssertEqual(events, ["active:first", "inactive:first", "active:second", "inactive:second"])
        appear(controller)
        XCTAssertEqual(events.last, "active:second")

        // Finishing deactivates the media for good, so a later reappearance doesn't restart it.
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
        // Count each time the shared media factory makes a view.
        var createdMedia = 0
        let media = WelcomeMedia {
            createdMedia += 1
            return LifecycleMediaView()
        }

        // Loading the view creates one media view per page.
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

        // Present a three-page flow modally so its transitions animate in a real window.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ])
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)

        // Find the controls and record the page size before any transition.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertTrue(controller.view.window === host.window)
        XCTAssertTrue(skip.isEnabled)
        let viewportSize = collection.bounds.size

        // Continue starts an animated transition to the second page.
        primary.sendActions(for: .touchUpInside)

        // The buttons stay enabled mid-transition.
        XCTAssertTrue(primary.isEnabled)
        XCTAssertTrue(skip.isEnabled)
        XCTAssertEqual(controller.currentPageID, "first")

        // Dismiss before the animation advances from the starting page. Mutating
        // contentOffset here would cancel the animation through a different path.
        await host.dismiss()

        // The interrupted transition lands on its target, which survives a same-size reappearance.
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

        // Interrupting again lands on the last redirected destination, the first page.
        await host.dismiss()
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertFalse(isShown(back))
    }

    @MainActor
    func testBackCompletesAfterAViewportResizeInterruptsIt() throws {
        // The first page's media counts its activations and keeps a reference to itself.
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

        // Host the flow, move to the second page, then let it appear.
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
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        try tap("welcome.back", in: controller)
        controller.view.frame.size = CGSize(width: 844, height: 390)
        layout(controller)

        // The flow lands on the first page, with only Skip shown.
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
        // Host a three-page flow.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }

        // Find the pages and both navigation buttons once the flow appears.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        appear(controller)
        let width = collection.bounds.width

        // Back fades in over the swipe away from the first page.
        collection.scrollViewWillBeginDragging(collection)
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

    /// The same accessible button advances and completes the flow through its primary action.
    @MainActor
    func testRoundedButtonUsesTheHostStyleAndAnnouncesTheCurrentAction() throws {
        var appearance = WelcomeAppearance()
        appearance.buttonTextColor = .systemYellow
        let strings = WelcomeStrings(back: "Previous", skip: "Later", continue: "Next", getStarted: "Go")
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")],
                                               appearance: appearance, strings: strings, entrance: nil)
        let recorder = OutcomeRecorder()
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }

        let button = try primaryButton(in: controller)
        XCTAssertEqual(button.textColor, appearance.buttonTextColor)
        XCTAssertTrue(button.isAccessibilityElement)
        XCTAssertTrue(button.accessibilityTraits.contains(.button))
        XCTAssertEqual(button.accessibilityLabel, strings.continue)

        button.sendActions(for: .primaryActionTriggered)
        layout(controller)
        XCTAssertEqual(button.accessibilityLabel, strings.getStarted)
        XCTAssertTrue(recorder.outcomes.isEmpty)
        button.sendActions(for: .primaryActionTriggered)
        XCTAssertEqual(recorder.outcomes, [.completed(WelcomeAnswers(values: [:]))])
    }

    @MainActor
    func testPrimaryTitleFollowsTheDestinationBeforeThePageSettles() throws {
        // Host a two-page flow.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }

        // The primary button starts as Continue on the first page.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary = try primaryButton(in: controller)
        appear(controller)
        let strings = WelcomeStrings()
        XCTAssertEqual(primary.text, strings.continue)

        // Releasing a swipe toward the last page shows Get Started while the page decelerates.
        collection.scrollViewWillBeginDragging(collection)
        collection.contentOffset.x = collection.bounds.width * 0.3
        XCTAssertEqual(primary.text, strings.continue)
        var target = CGPoint(x: collection.bounds.width, y: 0)
        collection.scrollViewWillEndDragging(collection, withVelocity: CGPoint(x: 1, y: 0),
                                             targetContentOffset: &target)
        XCTAssertEqual(primary.text, strings.getStarted)
        XCTAssertEqual(controller.currentPageID, "first")

        // A swipe that springs back restores Continue as soon as it's released.
        target = .zero
        collection.scrollViewWillEndDragging(collection, withVelocity: .zero, targetContentOffset: &target)
        XCTAssertEqual(primary.text, strings.continue)
    }

    @MainActor
    func testContinueShowsGetStartedAsTheTransitionToTheLastPageStarts() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Button transitions settle immediately when Reduce Motion is enabled.")
        }

        // Present a two-page flow modally so Continue animates.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let primary = try primaryButton(in: controller)
        let strings = WelcomeStrings()

        // The title changes as soon as Continue is tapped, while the page is still moving.
        primary.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertEqual(primary.text, strings.getStarted)
        await host.dismiss()
    }

    @MainActor
    func testContinueEasesIntoTheNextPageWithBothPagesAndTheFadesInStep() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Button transitions settle immediately when Reduce Motion is enabled.")
        }

        // Present a two-page flow modally so Continue animates.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)

        // Find the scroll view, each page's container, and Back.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let first = try XCTUnwrap((try find("welcome.content.first", in: controller.view) as UIScrollView).superview)
        let second = try XCTUnwrap((try find("welcome.content.second", in: controller.view) as UIScrollView).superview)
        let back = try navigationButton("welcome.back", in: controller)
        let width = pages.bounds.width

        // Continue starts the transition to the second page.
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

        // The samples pass through intermediate positions, with steps that shrink as it settles.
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

        // Present a four-page flow modally so Continue animates.
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third"), informationPage("fourth")
        ], entrance: nil)
        controller.delegate = recorder
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)

        // Find the scroll view and primary button.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary = try primaryButton(in: controller)
        let width = pages.bounds.width

        // Waits for the scroll animation to finish, then a moment longer for its completion.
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
        XCTAssertEqual(primary.text, WelcomeStrings().getStarted)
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
    func testOverscrollLetsShadowsReachTheViewportEdgeWithoutBleedingBetweenPages() throws {
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let controller = WelcomeViewController(pages: [
                informationPage("first"), informationPage("last")
            ], entrance: nil)
            controller.view.semanticContentAttribute = direction
            let host = ViewHost(controller, attachesToWindow: true)
            defer { host.close() }
            layout(controller)
            let pager: WelcomePagingView = try find("welcome.pages", in: controller.view)
            let first: UIScrollView = try find("welcome.content.first", in: pager)
            let last: UIScrollView = try find("welcome.content.last", in: pager)
            let pull: CGFloat = direction == .forceRightToLeft ? 60 : -60

            pager.contentOffset.x = pager.offset(forPage: 0).x + pull
            XCTAssertFalse(first.clipsToBounds)
            XCTAssertTrue(last.clipsToBounds)
            XCTAssertTrue(pager.clipsToBounds)

            pager.contentOffset.x = pager.bounds.width / 2
            XCTAssertTrue(first.clipsToBounds)
            XCTAssertTrue(last.clipsToBounds)

            pager.contentOffset.x = pager.offset(forPage: 1).x - pull
            XCTAssertTrue(first.clipsToBounds)
            XCTAssertFalse(last.clipsToBounds)
            pager.scroll(toPage: 1)
            XCTAssertTrue(last.clipsToBounds)
        }
    }

    @MainActor
    func testLayoutDuringARubberBandDoesNotDisturbTheScrollPosition() throws {
        // Host a two-page flow in a window, where the scroll view can bounce.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)

        // Pulled past the first page, as when the user rubber-bands, a layout pass, such as the one
        // releasing the swipe requests, must leave the scroll position for the scroll view to bounce back.
        pages.scrollViewWillBeginDragging(pages)
        pages.contentOffset.x = -60
        var target = CGPoint.zero
        pages.scrollViewWillEndDragging(pages, withVelocity: .zero, targetContentOffset: &target)
        controller.view.layoutIfNeeded()
        XCTAssertEqual(pages.contentOffset.x, -60, accuracy: 0.5)
        XCTAssertEqual(controller.currentPageID, "first")
    }

    @MainActor
    func testScrollingAnimationRunByUIKitSettlesOnItsPage() throws {
        // Host a three-page flow on its first page.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)

        // VoiceOver's three-finger scroll moves the pages with UIKit's own animation, without a
        // drag. When it ends, the flow commits the page it landed on.
        pages.contentOffset = pages.offset(forPage: 1)
        pages.scrollViewDidEndScrollingAnimation(pages)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertTrue(try navigationButton("welcome.back", in: controller).isEnabled)
    }

    @MainActor
    func testBackWaitsForASwipeInProgress() throws {
        // Host a three-page flow settled on its second page.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        pages.contentOffset = pages.offset(forPage: 1)
        pages.scrollViewDidEndScrollingAnimation(pages)
        XCTAssertEqual(controller.currentPageID, "second")

        // A swipe in progress belongs to the user's finger, so Back leaves the pages where they are.
        pages.scrollViewWillBeginDragging(pages)
        try tap("welcome.back", in: controller)
        XCTAssertEqual(pages.contentOffset, pages.offset(forPage: 1))

        // Letting go without momentum settles back on the same page.
        pages.scrollViewDidEndDragging(pages, willDecelerate: false)
        XCTAssertEqual(controller.currentPageID, "second")
    }

    @MainActor
    func testStrayScrollEventsLeaveTheFlowAlone() throws {
        // Host a three-page flow that records its outcome.
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary = try primaryButton(in: controller)

        // A release reported without a drag starting doesn't change the destination or the title.
        var target = pages.offset(forPage: 2)
        pages.scrollViewWillEndDragging(pages, withVelocity: .zero, targetContentOffset: &target)
        XCTAssertEqual(primary.text, WelcomeStrings().continue)

        // Momentum ending while Continue is still moving doesn't commit the page early.
        try tap("welcome.primary", in: controller)
        pages.scrollViewDidEndDecelerating(pages)
        XCTAssertEqual(controller.currentPageID, "first")

        // Once the flow has finished, further scrolling changes nothing and reports nothing more.
        try tap("welcome.skip", in: controller)
        pages.scrollViewWillBeginDragging(pages)
        pages.scrollViewDidScroll(pages)
        pages.scrollViewWillEndDragging(pages, withVelocity: .zero, targetContentOffset: &target)
        XCTAssertEqual(recorder.outcomes, [.skipped])
    }

    /// Mirroring an existing view moves the physical offset without changing the settled page.
    @MainActor
    func testReadingDirectionChangePreservesPageAtSameSize() throws {
        let definitions = [informationPage("first"), informationPage("last")]
        let controller = WelcomeViewController(pages: definitions, entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }

        controller.view.semanticContentAttribute = .forceLeftToRight
        layout(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        XCTAssertEqual(pages.contentOffset.x, 0)

        controller.view.semanticContentAttribute = .forceRightToLeft
        layout(controller)
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertEqual(pages.contentOffset.x, pages.pages[0].frame.minX)
        XCTAssertEqual(pages.nearestPage, 0)

        controller.view.semanticContentAttribute = .forceLeftToRight
        layout(controller)
        XCTAssertEqual(pages.contentOffset.x, 0)
        XCTAssertEqual(pages.nearestPage, 0)
    }

    /// Skip can reappear while Back is moving, before the settled page changes.
    @MainActor
    func testSkipDuringBackFromLastPageUsesSkipDismissal() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Back settles immediately with Reduce Motion.")
        let definitions = [informationPage("first"), informationPage("last")]
        let controller = WelcomeViewController(pages: definitions, entrance: nil)
        let recorder = OutcomeRecorder()
        controller.delegate = recorder
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        try tap("welcome.primary", in: controller)
        for _ in 0..<100 where controller.currentPageID != "last" {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(controller.currentPageID, "last")

        // Tap as soon as Skip becomes visible, while the model still identifies the last page.
        let skip = try navigationButton("welcome.skip", in: controller)
        try tap("welcome.back", in: controller)
        for _ in 0..<50 where (skip.layer.presentation()?.opacity ?? 0) < 0.5 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertGreaterThanOrEqual(skip.layer.presentation()?.opacity ?? 0, 0.5)
        XCTAssertEqual(controller.currentPageID, "last")
        let center = CGPoint(x: skip.bounds.midX, y: skip.bounds.midY)
        let hit = host.window.hitTest(skip.convert(center, to: host.window), with: nil)
        XCTAssertTrue(hit?.isDescendant(of: skip) == true)
        skip.sendActions(for: .touchUpInside)
        XCTAssertEqual(recorder.outcomes, [.skipped])
        XCTAssertFalse(controller.didComplete)
        XCTAssertEqual(WelcomeSheetAnimator.Timing.dismissal(of: controller).fadeDuration,
                       WelcomeSheetAnimator.Timing.standard.fadeDuration)
    }

    /// Skip remains actionable when a drag away from the final page reverses before settling.
    @MainActor
    func testSkipDuringReversedDragFromLastPageReportsOnce() throws {
        let definitions = [informationPage("first"), informationPage("last")]
        let controller = WelcomeViewController(pages: definitions, entrance: nil)
        let recorder = OutcomeRecorder()
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }
        try tap("welcome.primary", in: controller)
        appear(controller)
        XCTAssertEqual(controller.currentPageID, "last")

        // The predicted destination is the last page again, but Skip is still visible.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        pages.scrollViewWillBeginDragging(pages)
        pages.contentOffset.x = pages.bounds.width * 0.5
        var target = pages.offset(forPage: 1)
        pages.scrollViewWillEndDragging(pages, withVelocity: .zero, targetContentOffset: &target)
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertEqual(skip.alpha, 0.5, accuracy: 0.01)
        skip.sendActions(for: .touchUpInside)
        pages.scrollViewDidEndDecelerating(pages)
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(recorder.outcomes, [.skipped])
        XCTAssertFalse(controller.didComplete)
    }

    @MainActor
    func testSkipInterruptsASwipe() throws {
        // Host a three-page flow that records its outcome.
        let recorder = OutcomeRecorder()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ])
        controller.delegate = recorder
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        appear(controller)

        // Skip stays enabled halfway through a drag and can be tapped.
        collection.scrollViewWillBeginDragging(collection)
        collection.setContentOffset(CGPoint(x: collection.bounds.width * 0.5, y: 0), animated: false)
        XCTAssertTrue(try navigationButton("welcome.skip", in: controller).isEnabled)
        try tap("welcome.skip", in: controller)

        // The skip is reported and the pages stop responding to the swipe.
        XCTAssertEqual(recorder.outcomes, [.skipped])
        XCTAssertFalse(collection.isUserInteractionEnabled)
    }

    @MainActor
    func testInterruptedUserDragSnapsToTheNearestPageBeforeReappearing() throws {
        // Host a two-page flow.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ])
        let host = ViewHost(controller)
        defer { host.close() }

        // Find the controls under test once the flow appears.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        appear(controller)
        let width = collection.bounds.width

        // Drag past and short of halfway, each time snapping to the nearer page.
        let expectations: [(Double, Int, WelcomePage.ID)] = [(0.65, 1, "second"), (0.35, 0, "first")]
        for (partialOffset, expectedIndex, expectedID) in expectations {
            // Leave the drag partway between the pages.
            collection.scrollViewWillBeginDragging(collection)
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

            // Reappearing keeps the snapped page, with the indicator and controls ready to use.
            XCTAssertEqual(controller.currentPageID, expectedID)
            XCTAssertEqual(collection.contentOffset.x, width * CGFloat(expectedIndex), accuracy: 0.5)
            XCTAssertEqual(progress.currentPage, expectedIndex)
            XCTAssertTrue(primary.isEnabled)
            XCTAssertTrue(collection.isScrollEnabled)
        }
    }

    @MainActor
    func testPageIndicatorFollowsTheScrollBeforeThePageSettles() throws {
        // Host a three-page flow and let it appear.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)

        // Find the pages and the page indicator.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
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
        // Run the same swipes in both layout directions.
        let strings = WelcomeStrings()
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            // Host a four-page flow in this direction and let it appear.
            let controller = WelcomeViewController(pages: [
                informationPage("first"), informationPage("second"),
                informationPage("third"), informationPage("fourth")
            ], entrance: nil)
            controller.view.semanticContentAttribute = direction
            let host = ViewHost(controller)
            defer { host.close() }
            layout(controller)
            appear(controller)

            // Find the controls under test and confirm the direction took effect.
            let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
            let progress: UIPageControl = try find("welcome.progress", in: controller.view)
            let primary = try primaryButton(in: controller)
            let isRightToLeft = direction == .forceRightToLeft
            XCTAssertEqual(controller.view.effectiveUserInterfaceLayoutDirection,
                           isRightToLeft ? .rightToLeft : .leftToRight)

            // Converts a page position into a content offset, mirrored for right-to-left.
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
                // Catching the page keeps both the dot and the title on the visible page, rather than
                // flashing back to the settled page's.
                pages.scrollViewWillBeginDragging(pages)
                XCTAssertEqual(progress.currentPage, visibleIndex,
                               "Catching a moving page must not flash the last settled page's dot.")
                XCTAssertEqual(primary.text,
                               visibleIndex == 3 ? strings.getStarted : strings.continue,
                               "Catching a moving page must not flash the last settled page's title.")

                // Dragging moves the dot to whichever page is mostly on screen.
                pages.contentOffset = offset(for: swipe.position)
                visibleIndex = Int(swipe.position.rounded())
                XCTAssertEqual(progress.currentPage, visibleIndex)

                // Releasing points the dot and title at the landing page, but leaves the settled page.
                var target = offset(for: swipe.destination)
                pages.scrollViewWillEndDragging(pages, withVelocity: .zero,
                                                     targetContentOffset: &target)
                let destination = Int(swipe.destination)
                XCTAssertEqual(progress.currentPage, destination,
                               "Releasing a swipe must point the dot at where the pages will land.")
                XCTAssertEqual(primary.text,
                               destination == 3 ? strings.getStarted : strings.continue)
                pages.scrollViewDidEndDragging(pages, willDecelerate: true)
                XCTAssertEqual(progress.currentPage, destination)
                XCTAssertEqual(controller.currentPageID, "first")
            }

            // Once a swipe is allowed to finish, the settled state catches up without changing
            // the already-correct dot. A subsequent drag must begin from that same page.
            pages.contentOffset = offset(for: 2)
            pages.scrollViewDidEndDecelerating(pages)
            XCTAssertEqual(controller.currentPageID, "third")
            XCTAssertEqual(progress.currentPage, 2)
            pages.scrollViewWillBeginDragging(pages)
            XCTAssertEqual(progress.currentPage, 2)
            pages.scrollViewDidEndDragging(pages, willDecelerate: false)
            XCTAssertEqual(controller.currentPageID, "third")
            XCTAssertEqual(progress.currentPage, 2)
        }
    }
}
