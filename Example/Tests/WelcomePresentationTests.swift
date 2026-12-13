import UIKit
import XCTest
@testable import WelcomeKit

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
            if sizeClass == .regular {
                XCTAssertEqual(traits.userInterfaceLevel, .elevated)
                XCTAssertEqual(background, UIColor.systemBackground.resolvedColor(
                    with: UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: .dark),
                                                         UITraitCollection(userInterfaceLevel: .elevated)])))
            } else {
                XCTAssertEqual(traits.userInterfaceLevel, .base)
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
        XCTAssertEqual(dismissing?.transitionDuration(using: nil), duration)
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
                let flow = width == .compact ? controller.presentationContentView.layer : controller.view.layer

                // The host may dismiss later, after it has processed the outcome.
                try tap(complete ? "welcome.primary" : "welcome.skip", in: controller)
                let dismissal = Task { await host.dismiss(animated: true) }
                try await waitForModalAnimation(controller)

                let timing = complete && !UIAccessibility.isReduceMotionEnabled ? completion : standard
                try assertBackdropFade(in: container, timing: timing)
                try assertTransitionAnimation(on: flow, forKey: "opacity", timing: timing)
                if width == .compact {
                    try assertTransitionAnimation(on: controller.presentationBackgroundView.layer,
                                                  forKey: "opacity", timing: timing)
                }
                if !UIAccessibility.isReduceMotionEnabled {
                    try assertTransitionAnimation(on: flow, forKey: "transform", timing: timing)
                    let key = WelcomeSheetPresentationController.backdropZoomAnimationKey
                    try assertTransitionAnimation(on: host.presenter.view.layer, forKey: key, timing: timing)
                }
                await dismissal.value
                XCTAssertTrue(CATransform3DIsIdentity(host.presenter.view.layer.sublayerTransform))
            }
        }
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
        host.presenter.view.layer.sublayerTransform.m11
    }

    @MainActor
    func testAppBehindTheFlowStaysZoomedInWhileItIsPresented() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Reduce Motion leaves the app at its normal size.")

        // Present the flow with animation, and sample the app behind it partway through.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        let presenterLayer = host.presenter.view.layer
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

        // It stays zoomed in for as long as the flow is on screen.
        await presentation.value
        XCTAssertEqual(backdropScale(of: host), WelcomeSheetAnimator.backdropScale, accuracy: 0.0001)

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
    }

    @MainActor
    func testAppBehindTheFlowZoomsWithoutAnimationToo() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Reduce Motion leaves the app at its normal size.")

        // Presenting without animation, as at launch, still zooms the app behind the flow.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller, animated: false)
        XCTAssertEqual(backdropScale(of: host), WelcomeSheetAnimator.backdropScale, accuracy: 0.0001)

        // Dismissing without animation puts the app back as well.
        await host.dismiss()
        XCTAssertTrue(CATransform3DIsIdentity(host.presenter.view.layer.sublayerTransform))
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
        XCTAssertFalse(sheetLayer.shouldRasterize, "Arrival keeps the view hierarchy live.")
        XCTAssertFalse(controller.presentationContentView.layer.shouldRasterize)
        let arrivingSheet = try XCTUnwrap(controller.view.layer.presentation())
        XCTAssertGreaterThan(arrivingSheet.opacity, 0)
        XCTAssertLessThan(arrivingSheet.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            try assertTransitionAnimation(on: sheetLayer, forKey: "transform")
            XCTAssertLessThan(arrivingSheet.transform.m11, 1)
            XCTAssertGreaterThan(arrivingSheet.transform.m11, WelcomeSheetAnimator.flowScale)
        }

        // Inside the sheet, the content itself neither fades nor scales separately.
        XCTAssertEqual(controller.presentationContentView.alpha, 1)
        XCTAssertEqual(controller.presentationContentView.transform, .identity)

        // The rounded background is the sheet's first subview, matching its corners and ignoring touches.
        let background = controller.presentationBackgroundView
        XCTAssertEqual(background.alpha, 1)
        XCTAssertEqual(background.transform, .identity)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertGreaterThan(background.layer.cornerRadius, 0)
        XCTAssertEqual(background.layer.cornerRadius, controller.view.layer.cornerRadius)
        XCTAssertTrue(controller.view.subviews.first === background)
        XCTAssertFalse(background.isUserInteractionEnabled)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)

        // Let the arrival finish, then find the blur behind the sheet.
        await presentation.value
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

        // Begin an animated dismissal and sample it partway through.
        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)

        try assertBackdropFade(in: container)

        // The departing sheet fades as one live group at a linear pace, shrinking on the spring.
        XCTAssertTrue(sheetLayer.allowsGroupOpacity)
        XCTAssertFalse(sheetLayer.shouldRasterize, "Group opacity must not enable rasterization.")
        XCTAssertFalse(controller.presentationContentView.layer.shouldRasterize)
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
    func testFullScreenPresentationAnimationLeavesOnlyTheFlowBehind() async throws {
        // Note the background's color and the content layer's grouping before presenting.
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
        let presentation = Task { await host.present(controller, animated: true) }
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

        // Arrival animates live layers, without grouping or rasterizing the content.
        XCTAssertFalse(controller.presentationContentView.layer.allowsGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize, "Arrival keeps the view hierarchy live.")
        XCTAssertFalse(controller.view.layer.shouldRasterize)

        // The background is the first subview, a sibling of the content, square and full size.
        XCTAssertTrue(controller.view.subviews.first === background)
        XCTAssertTrue(background.superview === controller.presentationContentView.superview)
        XCTAssertFalse(background.isUserInteractionEnabled)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertEqual(background.transform, .identity)
        XCTAssertEqual(background.layer.cornerRadius, 0)

        // The background fades in at full size, keeping its color.
        let arrivingBackground = try XCTUnwrap(background.layer.presentation())
        XCTAssertGreaterThan(arrivingBackground.opacity, 0)
        XCTAssertLessThan(arrivingBackground.opacity, 1)
        XCTAssertEqual(arrivingBackground.transform.m11, 1)
        XCTAssertEqual(arrivingBackground.frame, controller.view.bounds)
        XCTAssertEqual(background.backgroundColor, backgroundColor)

        // The content fades in while zooming up, or without zooming when Reduce Motion is on.
        let arrivingContent = try XCTUnwrap(controller.presentationContentView.layer.presentation())
        XCTAssertGreaterThan(arrivingContent.opacity, 0)
        XCTAssertLessThan(arrivingContent.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertLessThan(arrivingContent.transform.m11, 1)
            XCTAssertGreaterThan(arrivingContent.transform.m11, WelcomeSheetAnimator.flowScale)
        } else {
            XCTAssertEqual(arrivingContent.transform.m11, 1)
        }

        // The page itself is clear, so only the full-size background draws behind the scaling content.
        let page: WelcomePageContentView = try XCTUnwrap(descendants(controller.view)
            .compactMap { $0 as? WelcomePageContentView }.first)
        XCTAssertEqual(page.backgroundColor?.cgColor.alpha ?? 0, 0,
                       "A scaled page must not draw a second, smaller background rectangle.")

        // Let the arrival finish.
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

        // Begin an animated dismissal and sample it partway through.
        let dismissal = Task { await host.dismiss(animated: true) }
        try await waitForModalAnimation(controller)

        // The departing content fades as one group, without rasterizing any layer.
        XCTAssertTrue(contentLayer.allowsGroupOpacity)
        XCTAssertFalse(contentLayer.shouldRasterize, "Group opacity must not enable rasterization.")
        XCTAssertFalse(controller.view.layer.shouldRasterize)
        XCTAssertFalse(background.layer.shouldRasterize)

        // The flow's own view stays in place, full size and opaque, along with the background.
        XCTAssertTrue(controller.view.superview === container)
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.view.transform, .identity)
        XCTAssertEqual(controller.view.alpha, 1)
        XCTAssertEqual(controller.view.backgroundColor?.cgColor.alpha ?? 0, 0)
        XCTAssertEqual(container.subviews.count, 3)
        XCTAssertEqual(background.frame, controller.view.bounds)
        XCTAssertEqual(background.transform, .identity)

        // The background fades out at full size, keeping its color.
        let departingBackground = try XCTUnwrap(background.layer.presentation())
        XCTAssertGreaterThan(departingBackground.opacity, 0)
        XCTAssertLessThan(departingBackground.opacity, 1)
        XCTAssertEqual(departingBackground.transform.m11, 1)
        XCTAssertEqual(departingBackground.frame, controller.view.bounds)
        XCTAssertEqual(background.backgroundColor, backgroundColor)

        // Both fades run at a linear pace, and the content's zoom follows the spring.
        try assertTransitionAnimation(on: background.layer, forKey: "opacity")
        try assertTransitionAnimation(on: controller.presentationContentView.layer, forKey: "opacity")
        if !UIAccessibility.isReduceMotionEnabled {
            try assertTransitionAnimation(on: controller.presentationContentView.layer, forKey: "transform")
        }

        // The content fades out while zooming down, or without zooming when Reduce Motion is on.
        let departingContent = try XCTUnwrap(controller.presentationContentView.layer.presentation())
        XCTAssertGreaterThan(departingContent.opacity, 0)
        XCTAssertLessThan(departingContent.opacity, 1)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertLessThan(departingContent.transform.m11, 1)
            XCTAssertGreaterThan(departingContent.transform.m11, WelcomeSheetAnimator.flowScale)
        } else {
            XCTAssertEqual(departingContent.transform.m11, 1)
        }

        // Once dismissed, every view and the content layer's grouping return to their resting state.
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
}

// MARK: - Fixtures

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
