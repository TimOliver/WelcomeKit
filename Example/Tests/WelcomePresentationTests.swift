import UIKit
import XCTest
@testable import WelcomeKit
@testable import WelcomeKitExample

/// The custom presentation: adapting between a sheet and full screen, its backdrop, and its animations.
final class WelcomePresentationTests: XCTestCase {

    // MARK: - Adaptation

    @MainActor
    func testPresentsAsACenteredSheetOnWideScreensAndFullScreenOnCompactOnes() throws {
        // Traits for each width class, and a controller to present from.
        let compact = UITraitCollection(horizontalSizeClass: .compact)
        let regular = UITraitCollection(horizontalSizeClass: .regular)
        let presenter = UIViewController()

        // By default the flow supplies its own presentation everywhere: a centered sheet where the
        // width is regular, and covering the screen where it's compact, over the blurred app.
        let controller = WelcomeViewController(pages: [informationPage("only")])
        XCTAssertEqual(controller.modalPresentationStyle, .custom)
        let transitioning = try XCTUnwrap(controller.transitioningDelegate)
        let presentation = try XCTUnwrap(transitioning.presentationController?(
            forPresented: controller, presenting: presenter, source: presenter))
        XCTAssertNil(presentation.delegate)
        XCTAssertEqual(presentation.adaptivePresentationStyle(for: compact), UIModalPresentationStyle.none)
        XCTAssertEqual(presentation.adaptivePresentationStyle(for: regular), UIModalPresentationStyle.none)

        // A host can't swap in a system presentation; the flow keeps its own.
        controller.modalPresentationStyle = .fullScreen
        XCTAssertEqual(controller.modalPresentationStyle, .custom)
    }

    @MainActor
    func testFloatingSheetsAreElevatedAndFullScreenFlowsAreNot() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        for sizeClass in [UIUserInterfaceSizeClass.regular, .compact] {
            // Present in a window of each width class, in Dark Mode.
            let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
            let host = try ModalHost()
            host.window.traitOverrides.horizontalSizeClass = sizeClass
            host.window.overrideUserInterfaceStyle = .dark
            await host.present(controller)

            // A floating sheet sits above the app, so the default background takes its elevated,
            // lighter shade; covering the screen, the flow keeps the base level and its true black.
            let traits = controller.traitCollection
            let background = controller.presentationBackgroundView.backgroundColor?.resolvedColor(with: traits)
            let exampleBackground = ExampleWelcome.appearance().backgroundColor.resolvedColor(with: traits)
            XCTAssertFalse(controller.view.clipsToBounds)
            XCTAssertFalse(controller.presentationBackgroundView.clipsToBounds)
            if sizeClass == .regular {
                XCTAssertEqual(traits.userInterfaceLevel, .elevated)
                XCTAssertNotEqual(exampleBackground, .black)
                XCTAssertEqual(background, UIColor.systemBackground.resolvedColor(
                    with: UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: .dark),
                                                         UITraitCollection(userInterfaceLevel: .elevated)])))
            } else {
                XCTAssertEqual(traits.userInterfaceLevel, .base)
                XCTAssertEqual(exampleBackground, .black)
            }
            host.close()
        }
    }

    @MainActor
    func testTransitioningDelegateSuppliesTheZoomAndFade() throws {
        // Ask the flow's transitioning delegate for its arrival and dismissal animators.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let presenter = UIViewController()
        let transitioning = try XCTUnwrap(controller.transitioningDelegate)
        let presenting = transitioning.animationController?(forPresented: controller, presenting: presenter, source: presenter)
        let dismissing = transitioning.animationController?(forDismissed: controller)

        // Only the zoom continues past the first third of the transition.
        let standard = WelcomeSheetAnimator.Timing.standard
        let duration = UIAccessibility.isReduceMotionEnabled ? standard.fadeDuration : standard.duration
        XCTAssertEqual(presenting?.transitionDuration(using: nil), duration)
        XCTAssertEqual(dismissing?.transitionDuration(using: nil), standard.fadeDuration)
        XCTAssertLessThan(standard.fadeDuration, standard.duration / 3)
        XCTAssertGreaterThan(standard.duration, 0.75, "Leave room for the zoom to settle.")
        XCTAssertLessThanOrEqual(standard.duration, 1)

        // The foreground travels farther than the app behind it on the same spring.
        XCTAssertGreaterThan(1 - WelcomeSheetAnimator.flowScale, WelcomeSheetAnimator.backdropScale - 1)
    }

    @MainActor
    func testGetStartedSlowsTheWholeRevealWhileSkipKeepsTheOriginalTiming() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }
        let standard = WelcomeSheetAnimator.Timing.standard
        let completion = WelcomeSheetAnimator.Timing.completion
        XCTAssertEqual(standard.fadeDuration, 0.18)
        XCTAssertGreaterThan(completion.fadeDuration, standard.fadeDuration)
        XCTAssertGreaterThan(completion.duration, standard.duration)
        XCTAssertLessThan(completion.fadeDuration, completion.duration / 3)

        for width in [UIUserInterfaceSizeClass.compact, .regular] {
            for complete in [false, true] {
                let host = try ModalHost()
                defer { host.close() }
                host.window.traitOverrides.horizontalSizeClass = width
                let pages = complete ? [informationPage("last")] : [informationPage("first"), informationPage("last")]
                let controller = WelcomeViewController(pages: pages, entrance: nil)
                await host.present(controller)
                let container = try XCTUnwrap(controller.presentationController?.containerView)
                let flow = controller.view.layer

                // The host may dismiss later, after it has processed the outcome.
                try tap(complete ? "welcome.primary" : "welcome.skip", in: controller)
                let dismissal = Task { await host.dismiss(animated: true) }
                try await waitForModalAnimation(controller)

                let timing = complete && !UIAccessibility.isReduceMotionEnabled ? completion : standard
                try assertBackdropFade(in: container, timing: timing)
                try assertTransitionAnimation(on: flow, forKey: "opacity", timing: timing)
                let content = controller.presentationBackgroundView.layer
                XCTAssertNil(content.animation(forKey: "opacity"))
                XCTAssertNil(content.animation(forKey: "transform"))
                // The blur must include the rounded silhouette, with no mask cutting off its spread.
                XCTAssertFalse(flow.masksToBounds)
                XCTAssertNil(content.animation(forKey: "filters.gaussianBlur.inputRadius"))
                let blur = flow.animation(forKey: "filters.gaussianBlur.inputRadius")
                if UIAccessibility.isReduceMotionEnabled {
                    XCTAssertNil(blur)
                } else {
                    let radius = try XCTUnwrap(blur as? CABasicAnimation)
                    XCTAssertEqual(radius.fromValue as? CGFloat, 0)
                    XCTAssertEqual(radius.toValue as? CGFloat, 36)
                    try assertTransitionAnimation(on: flow, forKey: "filters.gaussianBlur.inputRadius", timing: timing)
                    try assertTransitionAnimation(on: flow, forKey: "transform", timing: timing)
                    let key = WelcomeSheetPresentationController.backdropZoomAnimationKey
                    try assertTransitionAnimation(on: host.presenter.view.layer, forKey: key, timing: timing)
                }
                await dismissal.value
                XCTAssertTrue(flow.filters?.isEmpty ?? true)
                XCTAssertNil(flow.animation(forKey: "filters.gaussianBlur.inputRadius"))
                XCTAssertNil(flow.animation(forKey: "transform"))
                XCTAssertTrue(CATransform3DIsIdentity(host.presenter.view.layer.sublayerTransform))
                if !UIAccessibility.isReduceMotionEnabled {
                    XCTAssertGreaterThan(backdropScale(of: host), 1, "The app's zoom should outlast dismissal.")
                }
            }
        }
    }

    // MARK: - Interaction During Presentation

    /// Wait until the sheet is opaque and confirm the spring is still moving.
    @MainActor
    private func waitForPresentationTail(_ controller: WelcomeViewController) async throws {
        try await waitForModalAnimation(controller)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertNotNil(controller.view.layer.animation(forKey: "transform"))
    }

    /// Sample the window while UIKit is presenting and the footer is still fading.
    @MainActor
    func testPresentationTailAcceptsTouches() async throws {
        guard !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("This test needs the presentation spring and entrance fade.")
        }
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")],
                                               entrance: WelcomeEntrance(delay: 0.1, duration: 0.65, stagger: 0))
        let host = try ModalHost()
        defer { host.close() }
        let presentation = Task { await host.present(controller, animated: true) }
        try await waitForPresentationTail(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary = try primaryButton(in: controller)
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        XCTAssertNotNil(primary.layer.animation(forKey: "opacity"))
        for target in [primary, scroll] {
            let point = CGPoint(x: target.bounds.midX, y: target.bounds.midY)
            let hit = host.window.hitTest(target.convert(point, to: host.window), with: nil)
            XCTAssertTrue(hit?.isDescendant(of: target) == true, target.accessibilityIdentifier ?? "")
        }
        pages.scrollViewWillBeginDragging(pages)
        pages.contentOffset.x = pages.bounds.width * 0.4
        await presentation.value
        XCTAssertEqual(pages.position, 0.4, accuracy: 0.01)
        pages.scroll(toPage: 1)
        pages.scrollViewDidEndDecelerating(pages)
        XCTAssertEqual(controller.currentPageID, "second")
    }

    /// An early Continue tap should slide to the next page across the end of the zoom.
    @MainActor
    func testContinueDuringPresentationAnimatesToTheNextPage() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Reduce Motion skips the zoom and page slide.")
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")],
                                               entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        let presentation = Task { await host.present(controller, animated: true) }
        try await waitForPresentationTail(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "first")
        await presentation.value
        for _ in 0..<50 where controller.currentPageID != "second" {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertTrue(pages.isScrollEnabled)
    }

    /// Skip must reach a host that immediately dismisses, even when the zoom is still settling.
    @MainActor
    func testSkipDuringPresentationAllowsDismissal() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Reduce Motion skips the zoom.")
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")],
                                               entrance: nil)
        let delegate = DismissingHost()
        controller.delegate = delegate
        let host = try ModalHost()
        defer { host.close() }
        let presentation = Task { await host.present(controller, animated: true) }
        try await waitForPresentationTail(controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let center = CGPoint(x: skip.bounds.midX, y: skip.bounds.midY)
        let hit = host.window.hitTest(skip.convert(center, to: host.window), with: nil)
        XCTAssertTrue(hit?.isDescendant(of: skip) == true)
        skip.sendActions(for: .touchUpInside)
        await presentation.value
        for _ in 0..<75 where controller.view.window != nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(delegate.outcomes, [.skipped])
        XCTAssertNil(controller.view.window)
    }

    // MARK: - Backdrop & Animations

    /// UIKit applies the blur to the effect view's backdrop layer.
    @MainActor
    private func backdropLayer(of effectView: UIVisualEffectView) -> CALayer? {
        effectView.subviews.first { NSStringFromClass(type(of: $0)).lowercased().contains("backdrop") }?.layer
    }

    @MainActor
    private func blurRadius(of effectView: UIVisualEffectView) -> CGFloat {
        backdropLayer(of: effectView)?.value(forKeyPath: "filters.gaussianBlur.inputRadius") as? CGFloat ?? -1
    }

    /// Presents the flow as the sheet by giving the whole window a regular width.
    @available(iOS 17.0, *)
    @MainActor
    private func presentSheet(_ controller: WelcomeViewController, animated: Bool) async throws -> ModalHost {
        let host = try ModalHost()
        host.window.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller, animated: animated)
        return host
    }

    /// Waits for UIKit to start a modal animation, then samples it before its fade finishes.
    @MainActor
    private func waitForModalAnimation(_ controller: UIViewController) async throws {
        for _ in 0..<100 where controller.transitionCoordinator?.isAnimated != true {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(controller.transitionCoordinator?.isAnimated == true)
        try await Task.sleep(nanoseconds: 50_000_000)
    }

    /// Checks the actual Core Animation timing of a transition: the fade runs at a constant rate
    /// for its own short duration, while the zoom follows the spring it shares with the app behind.
    @MainActor
    private func assertTransitionAnimation(on layer: CALayer, forKey key: String,
                                           timing: WelcomeSheetAnimator.Timing = .standard,
                                          file: StaticString = #filePath, line: UInt = #line) throws {
        let animation = try XCTUnwrap(layer.animation(forKey: key),
                                      "Missing transition animation for \(key)", file: file, line: line)

        // Both zooms start in motion and settle together without overshooting.
        if key == "transform" || key == WelcomeSheetPresentationController.backdropZoomAnimationKey {
            let spring = try XCTUnwrap(animation as? CASpringAnimation, file: file, line: line)
            XCTAssertEqual(spring.duration, timing.duration, accuracy: 0.001, file: file, line: line)
            XCTAssertGreaterThan(spring.initialVelocity, 0, file: file, line: line)
            XCTAssertEqual(spring.initialVelocity, (spring.stiffness / spring.mass).squareRoot(),
                           accuracy: 0.001, file: file, line: line)
            XCTAssertEqual(spring.damping, 2 * (spring.mass * spring.stiffness).squareRoot(),
                           accuracy: 0.001, file: file, line: line)
            return
        }
        XCTAssertEqual(animation.duration, timing.fadeDuration,
                       accuracy: 0.001, file: file, line: line)

        // A nil Core Animation timing function means linear pacing. Explicit linear curves
        // have both Bezier control points on the diagonal, so input and output advance equally.
        if let curve = animation.timingFunction {
            for index in 1...2 {
                var point: [Float] = [0, 0]
                curve.getControlPoint(at: index, values: &point)
                XCTAssertEqual(point[0], point[1], accuracy: 0.0001,
                               "The \(key) animation must not ease in or out.", file: file, line: line)
            }
        }
    }

    /// The blur and dimming must finish alongside the flow's opacity in both directions.
    @MainActor
    private func assertBackdropFade(in container: UIView, timing: WelcomeSheetAnimator.Timing = .standard) throws {
        let blur = try XCTUnwrap(container.subviews.first as? UIVisualEffectView)
        let backdrop = try XCTUnwrap(backdropLayer(of: blur))
        try assertTransitionAnimation(on: backdrop, forKey: "filters.gaussianBlur.inputRadius", timing: timing)
        let dimming = try XCTUnwrap(container.subviews.dropFirst().first)
        try assertTransitionAnimation(on: dimming.layer, forKey: "opacity", timing: timing)
    }

    /// The scale the app behind the flow is drawn at, from its view's sublayer transform.
    @MainActor
    private func backdropScale(of host: ModalHost) -> CGFloat {
        let layer = host.presenter.view.layer
        return (layer.presentation() ?? layer).sublayerTransform.m11
    }

    @MainActor
    func testAppBehindTheFlowStaysZoomedInWhileItIsPresented() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Reduce Motion leaves the app at its normal size.")

        // Present the flow with animation, and sample the app behind it partway through.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        let presenterLayer = host.presenter.view.layer
        let scroll = UIScrollView(frame: host.window.bounds)
        scroll.contentSize = CGSize(width: scroll.bounds.width, height: scroll.bounds.height * 2)
        let button = UIButton(frame: CGRect(x: 60, y: 160, width: 120, height: 60))
        scroll.addSubview(button)
        host.presenter.view.addSubview(scroll)
        XCTAssertEqual(backdropScale(of: host), 1)
        let presentation = Task { await host.present(controller, animated: true) }
        try await waitForModalAnimation(controller)

        // The app zooms in on a spring, without a transform on its own view, which UIKit lays out.
        try assertTransitionAnimation(on: presenterLayer,
                                      forKey: WelcomeSheetPresentationController.backdropZoomAnimationKey)
        let arriving = try XCTUnwrap(presenterLayer.presentation()).sublayerTransform.m11
        XCTAssertGreaterThan(arriving, 1)
        XCTAssertLessThan(arriving, WelcomeSheetAnimator.backdropScale)
        XCTAssertEqual(host.presenter.view.transform, .identity)

        // The spring settles within a fraction of a point. UIKit still lays out the unscaled app.
        await presentation.value
        XCTAssertTrue(CATransform3DIsIdentity(host.presenter.view.layer.sublayerTransform))
        XCTAssertEqual(backdropScale(of: host), WelcomeSheetAnimator.backdropScale, accuracy: 0.001)

        // Dismissing zooms it back out, and leaves it exactly as it was.
        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)
        try assertTransitionAnimation(on: presenterLayer,
                                      forKey: WelcomeSheetPresentationController.backdropZoomAnimationKey)
        let departing = try XCTUnwrap(presenterLayer.presentation()).sublayerTransform.m11
        XCTAssertGreaterThan(departing, 1)
        XCTAssertLessThan(departing, WelcomeSheetAnimator.backdropScale)
        await dismissal.value
        XCTAssertTrue(CATransform3DIsIdentity(presenterLayer.sublayerTransform))

        // The sheet has faded out. Both the button and the empty scroll area can take touches
        // while the app's own spring is still returning it to normal size.
        let key = WelcomeSheetPresentationController.backdropZoomAnimationKey
        let spring = try XCTUnwrap(presenterLayer.animation(forKey: key))
        XCTAssertTrue(spring.isRemovedOnCompletion)
        for target in [button, scroll] {
            let center = CGPoint(x: target.bounds.midX, y: target.bounds.midY)
            let hit = host.window.hitTest(target.convert(center, to: host.window), with: nil)
            XCTAssertTrue(hit?.isDescendant(of: target) == true)
        }

        // Sample the presentation layer as the spring settles. The model is already at
        // identity, and Core Animation can retain the key until after the final frame.
        for _ in 0..<75 {
            if backdropScale(of: host) == 1, presenterLayer.animation(forKey: key) == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(backdropScale(of: host), 1, accuracy: 0.001)
        XCTAssertNil(presenterLayer.animation(forKey: key))
    }

    @MainActor
    func testAppBehindTheFlowZoomsWithoutAnimationToo() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Reduce Motion leaves the app at its normal size.")

        // Presenting without animation, as at launch, still zooms the app behind the flow.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller, animated: false)
        XCTAssertTrue(CATransform3DIsIdentity(host.presenter.view.layer.sublayerTransform))
        XCTAssertEqual(backdropScale(of: host), WelcomeSheetAnimator.backdropScale, accuracy: 0.0001)

        // Dismissing without animation puts the app back as well.
        await host.dismiss()
        XCTAssertTrue(CATransform3DIsIdentity(host.presenter.view.layer.sublayerTransform))
        XCTAssertNil(host.presenter.view.layer.animation(forKey: WelcomeSheetPresentationController.backdropZoomAnimationKey))
    }

    /// A floating sheet can expose the edges of the home screen before the first page appears.
    @MainActor
    func testExampleLaunchKeepsTheReplayButtonOutOfTheBackdrop() async throws {
        let host = try ModalHost()
        defer { host.close() }
        if #available(iOS 17.0, *) {
            host.window.traitOverrides.horizontalSizeClass = .regular
        }

        let coordinator = ExampleCoordinator(window: host.window)
        coordinator.start()
        let navigation = try XCTUnwrap(host.window.rootViewController as? UINavigationController)
        let home = try XCTUnwrap(navigation.topViewController as? DemoHomeViewController)
        XCTAssertEqual(host.window.backgroundColor, ExampleTheme.background)
        let welcome = try XCTUnwrap(navigation.presentedViewController as? WelcomeViewController)
        for _ in 0..<100 where welcome.view.window == nil || navigation.view.alpha == 0 {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertEqual(navigation.view.alpha, 1)
        XCTAssertTrue(welcome.presentationBackgroundView.window === host.window)
        XCTAssertEqual(welcome.presentationBackgroundView.frame, welcome.view.bounds)
        let button: UIButton = try find("example.present", in: home.view)
        XCTAssertTrue(button.isHidden)

        // The button belongs to the result screen as soon as there is a result to reveal.
        home.show(.skipped)
        home.view.layoutIfNeeded()
        XCTAssertFalse(button.isHidden)
        XCTAssertEqual(button.configuration?.title, "Present Again")
        navigation.dismiss(animated: false)
    }

    /// Replaying and skipping must keep both sections while clearing the earlier answer.
    @MainActor
    func testHomeSeparatesStatusAndProjectsAfterSkippingAReplay() throws {
        let home = DemoHomeViewController {}
        let host = ViewHost(home, attachesToWindow: true)
        defer { host.close() }
        let table: UITableView = try find("example.home", in: home.view)
        let projects = IndexPath(row: 0, section: 1)

        home.show(.completed(WelcomeAnswers(values: [.addSamples: true])))
        layout(home)
        XCTAssertEqual(table.cellForRow(at: projects)?.accessibilityValue, "Added")

        home.show(.skipped)
        layout(home)
        XCTAssertEqual(table.numberOfSections, 2)
        XCTAssertNil(home.tableView(table, titleForHeaderInSection: 0))
        XCTAssertEqual(home.tableView(table, titleForHeaderInSection: 1), "Results")
        XCTAssertEqual(table.numberOfRows(inSection: 0), 1)
        XCTAssertEqual(table.numberOfRows(inSection: 1), 1)
        XCTAssertEqual(table.cellForRow(at: projects)?.accessibilityValue, "No selection")
    }

    /// On a short screen, the last result can scroll clear while the replay action stays in reach.
    @MainActor
    func testPresentAgainStaysAtTheBottomAsResultsScroll() throws {
        let home = DemoHomeViewController {}
        home.show(.skipped)
        let host = ViewHost(home, size: CGSize(width: 667, height: 250), attachesToWindow: true)
        defer { host.close() }
        home.additionalSafeAreaInsets.bottom = 32
        layout(home)

        let table: UITableView = try find("example.home", in: home.view)
        let button: UIButton = try find("example.present", in: home.view)
        let frame = button.convert(button.bounds, to: home.view)
        XCTAssertFalse(button.isHidden)
        XCTAssertEqual(frame.maxY, home.view.bounds.maxY - home.view.safeAreaInsets.bottom, accuracy: 1)
        XCTAssertEqual(frame.midX, home.view.bounds.midX, accuracy: 1)

        let bottom = table.contentSize.height + table.adjustedContentInset.bottom - table.bounds.height
        XCTAssertGreaterThan(bottom, table.contentOffset.y)
        table.setContentOffset(CGPoint(x: 0, y: bottom), animated: false)
        table.layoutIfNeeded()
        XCTAssertEqual(button.convert(button.bounds, to: home.view), frame)
        let lastRow = table.rectForRow(at: IndexPath(row: 0, section: 1))
        XCTAssertLessThan(table.convert(lastRow, to: home.view).maxY, frame.minY)
    }

    @MainActor
    func testFirstLayoutDoesNotAnimateTheBackgroundFromZero() async throws {
        let host = try ModalHost()
        defer { host.close() }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            host.presenter.onNextAppearance = { continuation.resume() }
            host.window.makeKeyAndVisible()
        }
        let controller = WelcomeViewController(pages: [informationPage("first")])
        host.presenter.addChild(controller)
        host.presenter.view.addSubview(controller.view)
        controller.didMove(toParent: host.presenter)

        // UIKit can lay out a newly attached view inside an existing launch animation.
        UIView.animate(withDuration: 0.5) {
            controller.view.frame = CGRect(x: 0, y: 0, width: 540, height: 620)
            controller.view.layoutIfNeeded()
        }

        let background = controller.presentationBackgroundView
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertNil(background.layer.animation(forKey: "bounds.size"))
        XCTAssertNil(background.layer.animation(forKey: "position"))
    }

    @MainActor
    func testSheetPresentedWithoutAnimationAppearsAtItsSizeWithoutResizing() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Present the flow as a sheet without animation, as an app does at launch, over a window
        // large enough that the sheet measures itself wider than the presentation's default.
        let options = (0..<8).map { WelcomeOption(id: WelcomeOption.ID(rawValue: "option\($0)"), title: "Option \($0)") }
        let controller = WelcomeViewController(pages: [optionsPage("tall", choices: options)], entrance: nil)
        let host = try ModalHost()
        host.window.traitOverrides.horizontalSizeClass = .regular
        let presentation = Task { await host.present(controller, animated: false) }
        for _ in 0..<100 where controller.view.window == nil {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertNotEqual(controller.preferredContentSize, WelcomeSheetLayout.defaultSize,
                          "The page must be tall enough for the sheet to measure a size of its own.")

        // Measuring its pages during the first layout must not make the sheet, or anything inside
        // it, glide to that size from nothing.
        for view in [controller.view!] + descendants(controller.view) {
            let resizing = (view.layer.animationKeys() ?? []).filter { $0.hasPrefix("bounds") || $0.hasPrefix("position") }
            XCTAssertEqual(resizing, [], "\(type(of: view)) arrives at its size rather than growing into it.")
        }
        await presentation.value
        XCTAssertEqual(controller.view.frame, controller.presentationController?.frameOfPresentedViewInContainerView)
        await host.dismiss()
        host.close()

        // At launch the app presents straight after showing its window, before anything has
        // appeared or been laid out, and the flow must arrive at its size then as well.
        let launchController = WelcomeViewController(pages: [optionsPage("tall", choices: options)], entrance: nil)
        let launchHost = try ModalHost()
        defer { launchHost.close() }
        launchHost.window.traitOverrides.horizontalSizeClass = .regular
        launchHost.window.makeKeyAndVisible()
        launchHost.presenter.present(launchController, animated: false)
        for _ in 0..<6 {
            for view in [launchController.view!] + descendants(launchController.view) {
                let resizing = (view.layer.animationKeys() ?? []).filter { $0.hasPrefix("bounds") || $0.hasPrefix("position") }
                XCTAssertEqual(resizing, [], "\(type(of: view)) arrives at its size rather than growing into it.")
            }
            await Task.yield()
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertEqual(launchController.view.frame,
                       launchController.presentationController?.frameOfPresentedViewInContainerView)
    }

    @MainActor
    func testSheetBlursAndDimsTheAppBehindIt() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Present the flow as a sheet, without animation.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try await presentSheet(controller, animated: false)
        defer { host.close() }

        // Find the blur and dimming views the presentation adds to its container.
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

        // Dismissing the sheet removes both from the container.
        await host.dismiss()
        XCTAssertNil(blur.superview)
        XCTAssertNil(dimming.superview)
    }

    @MainActor
    func testCancelledPresentationRemovesTheBackdrop() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Present the flow as a sheet, which adds the blur and dimming behind it.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try await presentSheet(controller, animated: false)
        defer { host.close() }
        let presentation = try XCTUnwrap(controller.presentationController)
        let container = try XCTUnwrap(presentation.containerView)
        let backdrop = container.subviews.filter { $0 !== controller.view }
        XCTAssertEqual(backdrop.count, 2)

        // If UIKit reports the presentation as cancelled, as when an interactive one is abandoned,
        // the backdrop goes with it rather than leaving the app blurred.
        presentation.presentationTransitionDidEnd(false)
        XCTAssertTrue(backdrop.allSatisfy { $0.superview == nil })
    }

    @MainActor
    func testAnimatorCompletesAFailedTransitionWithoutItsController() {
        // A transition context missing the flow's controller can't be animated, but must still end,
        // or UIKit would wait on it indefinitely.
        for isPresenting in [true, false] {
            let context = EmptyTransitionContext()
            WelcomeSheetAnimator(isPresenting: isPresenting).animateTransition(using: context)
            XCTAssertEqual(context.completions, [false])
        }
    }

    @MainActor
    func testAnimatorFallsBackToTheControllersViewWhenTheContextHasNone() async throws {
        // Custom presentations may not supply the presented view separately from its controller.
        let context = EmptyTransitionContext()
        let controller = UIViewController()
        context.controller = controller
        WelcomeSheetAnimator(isPresenting: true).animateTransition(using: context)

        // The animator adds the controller's own view, then completes once the zoom settles.
        XCTAssertTrue(controller.view.superview === context.containerView)
        for _ in 0..<200 where context.completions.isEmpty {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(context.completions, [true])
    }

    @MainActor
    func testPresentationAnimationLeavesTheSheetSettled() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Note the sheet layer's grouping, then begin an animated sheet presentation and sample it partway.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let sheetLayer = controller.view.layer
        let originalGroupOpacity = sheetLayer.allowsGroupOpacity
        let host = try ModalHost()
        defer { host.close() }
        host.window.traitOverrides.horizontalSizeClass = .regular
        let presentation = Task { await host.present(controller, animated: true) }
        try await waitForModalAnimation(controller)

        let container = try XCTUnwrap(controller.presentationController?.containerView)
        try assertBackdropFade(in: container)
        try assertTransitionAnimation(on: sheetLayer, forKey: "opacity")

        // A floating sheet still scales as one surface, including its rounded background.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        XCTAssertTrue(sheetLayer.filters?.isEmpty ?? true)
        XCTAssertTrue(pages.layer.filters?.isEmpty ?? true)
        XCTAssertFalse(sheetLayer.shouldRasterize, "Arrival keeps the view hierarchy live.")
        XCTAssertFalse(pages.layer.shouldRasterize)
        let arrivingSheet = try XCTUnwrap(controller.view.layer.presentation())
        XCTAssertGreaterThan(arrivingSheet.opacity, 0)
        XCTAssertLessThan(arrivingSheet.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            try assertTransitionAnimation(on: sheetLayer, forKey: "transform")
            XCTAssertLessThan(arrivingSheet.transform.m11, 1)
            XCTAssertGreaterThan(arrivingSheet.transform.m11, WelcomeSheetAnimator.flowScale)
        }

        // Inside the sheet, the content itself neither fades nor scales separately.
        XCTAssertEqual(pages.alpha, 1)
        XCTAssertEqual(pages.transform, .identity)

        // The fill and the existing scroll viewport share the same corners without a wrapper.
        let background = controller.presentationBackgroundView
        XCTAssertTrue(background.superview === controller.view)
        XCTAssertTrue(pages.superview === controller.view)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertEqual(pages.frame, controller.view.bounds)
        XCTAssertFalse(controller.view.clipsToBounds)
        XCTAssertFalse(background.clipsToBounds)
        XCTAssertGreaterThan(topLeftRadius(of: background), 0)
        XCTAssertEqual(topLeftRadius(of: background), topLeftRadius(of: pages))
        let bar: UIVisualEffectView = try find("welcome.footer.background", in: controller.view)
        XCTAssertTrue(bar.clipsToBounds)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(bar.effectiveRadius(corner: .bottomLeft), topLeftRadius(of: background))
            XCTAssertEqual(bar.effectiveRadius(corner: .bottomRight), topLeftRadius(of: background))
            XCTAssertEqual(bar.effectiveRadius(corner: .topLeft), 0)
        } else {
            XCTAssertEqual(bar.layer.cornerRadius, topLeftRadius(of: background))
            XCTAssertEqual(bar.layer.maskedCorners, [.layerMinXMaxYCorner, .layerMaxXMaxYCorner])
        }
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)

        // Let the arrival finish, then find the blur behind the sheet.
        await presentation.value
        let blur = try XCTUnwrap(container.subviews.compactMap { $0 as? UIVisualEffectView }.first)
        XCTAssertFalse(controller.view.clipsToBounds)

        // Once the zoom and fade finish, the sheet rests opaque and at full size,
        // directly in the container again.
        XCTAssertTrue(controller.view.superview === container)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertTrue(controller.view.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(controller.view.frame, controller.presentationController?.frameOfPresentedViewInContainerView)
        XCTAssertEqual(container.subviews.count, 3, "Only the blur, the dimming, and the sheet remain.")
        XCTAssertEqual(blurRadius(of: blur), 10, accuracy: 0.5)

        // Begin an animated dismissal and sample it partway through.
        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)

        try assertBackdropFade(in: container)

        // The departing sheet fades as one live group at a linear pace, shrinking on the spring.
        XCTAssertTrue(sheetLayer.allowsGroupOpacity)
        XCTAssertFalse(sheetLayer.shouldRasterize, "Group opacity must not enable rasterization.")
        XCTAssertFalse(pages.layer.shouldRasterize)
        try assertTransitionAnimation(on: controller.view.layer, forKey: "opacity")
        if !UIAccessibility.isReduceMotionEnabled {
            try assertTransitionAnimation(on: controller.view.layer, forKey: "transform")
        }

        // Once dismissed, the backdrop is gone and the sheet layer's original grouping is restored.
        await dismissal.value
        XCTAssertNil(blur.superview)
        XCTAssertNil(controller.view.window)
        XCTAssertEqual(sheetLayer.allowsGroupOpacity, originalGroupOpacity)
        XCTAssertFalse(sheetLayer.shouldRasterize)
    }

    @MainActor
    func testFullScreenBackgroundAndContentZoomTogether() async throws {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        controller.loadViewIfNeeded()
        let root = try XCTUnwrap(controller.view)
        let content: WelcomePagingView = try find("welcome.pages", in: root)
        let background = controller.presentationBackgroundView
        let color = background.backgroundColor
        let originalGroupOpacity = root.layer.allowsGroupOpacity
        let host = try ModalHost()
        defer { host.close() }
        if #available(iOS 17.0, *) {
            host.window.traitOverrides.horizontalSizeClass = .compact
        }

        // A direct window child gives us the window's corner sizes without the presentation hierarchy.
        let reference = UIView(frame: host.window.bounds)
        if #available(iOS 26.0, *) {
            reference.cornerConfiguration = .corners(radius: .containerConcentric())
            host.window.insertSubview(reference, at: 0)
        }

        /// Both siblings match the display while moving, with no mask on their common parent.
        func checkCorners() {
            guard #available(iOS 26.0, *), !UIAccessibility.isReduceMotionEnabled else { return }
            reference.layoutIfNeeded()
            for corner: UIRectCorner in [.topLeft, .topRight, .bottomLeft, .bottomRight] {
                for surface in [background, content] {
                    XCTAssertEqual(surface.effectiveRadius(corner: corner),
                                   reference.effectiveRadius(corner: corner), accuracy: 0.5)
                }
            }
        }

        // The model stays at window size so UIKit resolves the same corners through both zooms.
        func checkTransition() throws {
            let container = try XCTUnwrap(root.superview)
            XCTAssertEqual(root.frame, container.bounds)
            XCTAssertEqual(root.transform, .identity)
            XCTAssertFalse(root.clipsToBounds)
            XCTAssertFalse(background.clipsToBounds)
            XCTAssertFalse(root.layer.shouldRasterize)
            XCTAssertTrue(content.superview === root)
            XCTAssertEqual(content.frame, root.bounds)
            XCTAssertTrue(background.superview === root)
            XCTAssertEqual(background.frame, root.bounds)
            XCTAssertEqual(background.backgroundColor, color)
            XCTAssertEqual(content.alpha, 1)
            XCTAssertEqual(content.transform, .identity)
            XCTAssertNil(content.layer.animation(forKey: "transform"))
            XCTAssertNil(content.layer.animation(forKey: "opacity"))
            try assertTransitionAnimation(on: root.layer, forKey: "opacity")
            let visible = try XCTUnwrap(root.layer.presentation())
            XCTAssertGreaterThan(visible.opacity, 0)
            XCTAssertLessThan(visible.opacity, 1)
            if UIAccessibility.isReduceMotionEnabled {
                XCTAssertEqual(visible.transform.m11, 1)
            } else {
                try assertTransitionAnimation(on: root.layer, forKey: "transform")
                XCTAssertGreaterThan(visible.transform.m11, WelcomeSheetAnimator.flowScale)
                XCTAssertLessThan(visible.transform.m11, 1)
                if #unavailable(iOS 26.0), root.safeAreaInsets.bottom > 0 {
                    for surface in [background, content] {
                        XCTAssertGreaterThan(try XCTUnwrap(surface.layer.presentation()).cornerRadius, 0)
                        XCTAssertEqual(surface.layer.cornerRadius, 0)
                    }
                }
            }
            checkCorners()
        }

        let presentation = Task { await host.present(controller, animated: true) }
        try await waitForModalAnimation(controller)
        try checkTransition()
        XCTAssertTrue(content.layer.filters?.isEmpty ?? true)
        await presentation.value
        XCTAssertEqual(topLeftRadius(of: background), 0, "The background must fill the window after the zoom.")
        XCTAssertEqual(content.frame, root.bounds)

        // The app stays visible behind the flow, blurred and dimmed until dismissal.
        let container = try XCTUnwrap(controller.presentationController?.containerView)
        let blur = try XCTUnwrap(container.subviews.compactMap { $0 as? UIVisualEffectView }.first)
        XCTAssertEqual(blurRadius(of: blur), 10, accuracy: 0.5)
        XCTAssertEqual(root.frame, container.bounds)
        XCTAssertEqual(root.alpha, 1)
        XCTAssertEqual(container.subviews.count, 3)
        XCTAssertNotNil(host.presenter.view.window)

        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)
        try checkTransition()
        XCTAssertTrue(root.layer.allowsGroupOpacity)
        await dismissal.value
        XCTAssertNil(root.window)
        XCTAssertEqual(root.alpha, 1)
        XCTAssertEqual(root.transform, .identity)
        XCTAssertEqual(root.layer.allowsGroupOpacity, originalGroupOpacity)
        XCTAssertEqual(background.backgroundColor, color)
    }
}

// MARK: - Fixtures

/// Mirrors the sample's immediate dismissal when the flow finishes.
@MainActor
private final class DismissingHost: WelcomeViewControllerDelegate {
    private(set) var outcomes: [WelcomeOutcome] = []

    /// Record the action and ask UIKit to close the flow.
    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome) {
        outcomes.append(outcome)
        controller.dismiss(animated: true)
    }
}

/// A transition context without any views, and optionally a controller, recording how it completes.
@MainActor
private final class EmptyTransitionContext: NSObject, UIViewControllerContextTransitioning {

    private(set) var completions: [Bool] = []

    /// The controller returned for either side of the transition, if any.
    var controller: UIViewController?

    let containerView = UIView()
    var isAnimated: Bool { true }
    var isInteractive: Bool { false }
    var transitionWasCancelled: Bool { false }
    var presentationStyle: UIModalPresentationStyle { .custom }
    var targetTransform: CGAffineTransform { .identity }

    func updateInteractiveTransition(_ percentComplete: CGFloat) {}
    func finishInteractiveTransition() {}
    func cancelInteractiveTransition() {}
    func pauseInteractiveTransition() {}
    func completeTransition(_ didComplete: Bool) { completions.append(didComplete) }
    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { controller }
    func view(forKey key: UITransitionContextViewKey) -> UIView? { nil }
    func initialFrame(for vc: UIViewController) -> CGRect { .zero }
    func finalFrame(for vc: UIViewController) -> CGRect { .zero }
}
