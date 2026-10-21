import UIKit
import XCTest
@testable import WelcomeKit

/// Page navigation, outcomes, and the media lifecycle across interrupted transitions.
final class WelcomeNavigationTests: XCTestCase {

    // MARK: - Outcomes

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
}
