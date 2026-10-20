//
//  WelcomeSheetPresentation.swift
//
//  Copyright 2026 Timothy Oliver. All rights reserved.
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//  OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
//  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
//  IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

import BlurUIKit
import UIKit

/// Supplies the flow's own sheet presentation. The system's form sheet only floats on some
/// devices, and is attached to the bottom edge on others, such as an unfolded iPhone Duo, so the
/// flow centers itself instead wherever the width is regular.
@MainActor
internal final class WelcomeSheetTransitioningDelegate: NSObject, UIViewControllerTransitioningDelegate {

    /// Decides when the sheet gives way to a full-screen presentation, such as in compact width.
    weak var adaptationDelegate: UIAdaptivePresentationControllerDelegate?

    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?,
                                source: UIViewController) -> UIPresentationController? {
        let controller = WelcomeSheetPresentationController(presentedViewController: presented,
                                                            presenting: presenting)
        controller.delegate = adaptationDelegate
        return controller
    }

    /// The flow zooms and sharpens into place as it's presented, whether as a sheet or full screen.
    func animationController(forPresented presented: UIViewController, presenting: UIViewController,
                             source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        WelcomeSheetAnimator(isPresenting: true)
    }

    /// The flow shrinks and blurs away as it's dismissed.
    func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        WelcomeSheetAnimator(isPresenting: false)
    }
}

/// Zooms the flow in from slightly smaller, decelerating as it lands, while it fades in and
/// sharpens from a blur. On dismissal it shrinks and fades at a steady rate while it blurs away.
/// Reduce Motion keeps only the fade.
@MainActor
internal final class WelcomeSheetAnimator: NSObject, UIViewControllerAnimatedTransitioning {

    /// How long the presentation and dismissal take.
    static let duration: TimeInterval = 0.45

    /// The scale the flow starts from and shrinks back to.
    private static let restingScale: CGFloat = 0.95

    /// The gaussian blur radius, in points, the flow starts from and blurs back to.
    private static let blurRadius: CGFloat = 32

    /// How far beyond the screen the full-screen flow's background extends while it zooms, as a
    /// share of the screen, so the flow's edges never come into view.
    private static let fullScreenOverflow: CGFloat = 0.1

    /// Whether this animates the flow in, rather than out.
    private let isPresenting: Bool

    init(isPresenting: Bool) {
        self.isPresenting = isPresenting
    }

    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        Self.duration
    }

    func animateTransition(using context: any UIViewControllerContextTransitioning) {
        let key: UITransitionContextViewControllerKey = isPresenting ? .to : .from
        guard let controller = context.viewController(forKey: key),
              let view = context.view(forKey: isPresenting ? .to : .from) ?? controller.view else {
            context.completeTransition(false)
            return
        }
        let reducesMotion = UIAccessibility.isReduceMotionEnabled
        let resting = CGAffineTransform(scaleX: Self.restingScale, y: Self.restingScale)
        let container = context.containerView
        let finalFrame = context.finalFrame(for: controller)

        // The flow masks its rounded corners, which would cut a blur off at its edges, so the
        // flow zooms, fades, and blurs inside a wrapper whose unmasked layer carries the filter.
        // The wrapper's bounds share the container's coordinates, so a layout pass that places
        // the flow during the transition still lands it in the right place.
        let wrapper = UIView(frame: finalFrame)
        wrapper.bounds = finalFrame
        if isPresenting {
            container.addSubview(wrapper)
            view.frame = finalFrame
            wrapper.addSubview(view)
            wrapper.alpha = 0
            if !reducesMotion {
                wrapper.transform = resting
                wrapper.blurRadius = Self.blurRadius
            }
        } else {
            container.insertSubview(wrapper, aboveSubview: view)
            wrapper.addSubview(view)
        }

        // A full-screen flow would show its edges as it shrinks, so a background in its color,
        // larger than the screen, sits behind it and fades with it instead of zooming.
        var background: UIView?
        if !reducesMotion, finalFrame == container.bounds {
            let overflow = UIView(frame: finalFrame.insetBy(dx: -finalFrame.width * Self.fullScreenOverflow,
                                                            dy: -finalFrame.height * Self.fullScreenOverflow))
            overflow.backgroundColor = view.backgroundColor
            overflow.alpha = wrapper.alpha
            container.insertSubview(overflow, belowSubview: wrapper)
            background = overflow
        }

        // The blur eases with the fade, clearing as the flow arrives and gathering as it leaves.
        if !reducesMotion {
            wrapper.setBlurRadiusAnimated(radius: isPresenting ? 0 : Self.blurRadius, duration: Self.duration)
        }
        let fadeAnimator = UIViewPropertyAnimator(duration: Self.duration, curve: .linear)
        fadeAnimator.addAnimations { [isPresenting] in
            wrapper.alpha = isPresenting ? 1 : 0
            background?.alpha = isPresenting ? 1 : 0
        }
        fadeAnimator.addCompletion { [isPresenting] _ in
            // Hand the flow back to the container as it rests, with no filter to cost an
            // offscreen pass. A flow that's leaving goes with the wrapper.
            let completed = !context.transitionWasCancelled
            background?.removeFromSuperview()
            wrapper.blurRadius = 0
            wrapper.transform = .identity
            if isPresenting == completed {
                view.frame = finalFrame
                container.insertSubview(view, aboveSubview: wrapper)
            }
            wrapper.removeFromSuperview()
            context.completeTransition(completed)
        }
        fadeAnimator.startAnimation()

        // Arriving decelerates into place; leaving shrinks at a constant rate.
        if !reducesMotion {
            UIView.animate(withDuration: Self.duration, delay: 0,
                           options: isPresenting ? .curveEaseOut : .curveLinear) {
                wrapper.transform = self.isPresenting ? .identity : resting
            }
        }
    }
}

/// Centers the presented flow over the app at its preferred content size, within the screen's
/// safe area, and blurs and dims the app behind it. The flow rounds its own corners.
@MainActor
internal final class WelcomeSheetPresentationController: UIPresentationController {

    /// The closest the sheet comes to the edges of the safe area.
    private static let screenMargin: CGFloat = 16

    /// The size used until the presented controller reports one of its own.
    private static let fallbackSize = CGSize(width: 540, height: 620)

    /// Dims the app behind the sheet. Taps on it do nothing, since the flow can't be dismissed
    /// without an outcome.
    private let dimmingView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        view.alpha = 0
        return view
    }()

    /// How far the app behind the sheet is blurred, in points.
    private static let backdropBlurRadius: CGFloat = 10

    /// Blurs the app behind the sheet. Only its blur is used; the dimming above it darkens the app.
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))

    /// Sets the blur and dimming behind the sheet, animating when called inside an animation.
    /// - Parameter shown: Whether the sheet is there to be seen behind.
    private func setBackdropShown(_ shown: Bool) {
        blurView.blurEffectRadius = shown ? Self.backdropBlurRadius : 0
        dimmingView.alpha = shown ? 1 : 0
    }

    private func removeBackdrop() {
        blurView.removeFromSuperview()
        dimmingView.removeFromSuperview()
    }

    /// The presenting controller's view stays in place, so the app remains visible behind the sheet.
    override var shouldRemovePresentersView: Bool { false }

    /// The sheet's frame: its preferred size, no larger than the safe area allows, centered on the
    /// screen. Where the safe area is uneven, as beside a vertical bar's strip, the sheet moves
    /// off center only as far as it must to stay within the safe area.
    override var frameOfPresentedViewInContainerView: CGRect {
        guard let containerView else { return .zero }
        let bounds = containerView.bounds
        let available = bounds.inset(by: containerView.safeAreaInsets)
            .insetBy(dx: Self.screenMargin, dy: Self.screenMargin)
        var size = presentedViewController.preferredContentSize
        if size.width <= 0 || size.height <= 0 {
            size = Self.fallbackSize
        }
        size.width = min(size.width, available.width)
        size.height = min(size.height, available.height)

        func centered(_ length: CGFloat, on center: CGFloat, within minimum: CGFloat, _ maximum: CGFloat) -> CGFloat {
            min(max(center - length / 2, minimum), maximum - length).rounded()
        }
        return CGRect(x: centered(size.width, on: bounds.midX, within: available.minX, available.maxX),
                      y: centered(size.height, on: bounds.midY, within: available.minY, available.maxY),
                      width: size.width, height: size.height)
    }

    /// Blurs and dims the app alongside the sheet's arrival.
    override func presentationTransitionWillBegin() {
        super.presentationTransitionWillBegin()
        guard let containerView else { return }
        blurView.frame = containerView.bounds
        dimmingView.frame = containerView.bounds
        containerView.insertSubview(blurView, at: 0)
        containerView.insertSubview(dimmingView, aboveSubview: blurView)
        blurView.dimmingAlpha = 0
        setBackdropShown(false)

        // VoiceOver stays within the sheet, like a system sheet.
        presentedView?.accessibilityViewIsModal = true

        animateBackdrop(shown: true)
    }

    /// Fades the backdrop over the transition at a constant rate, like the flow's own fade, rather
    /// than with the transition coordinator's easing. BlurUIKit paces the blur's radius itself.
    private func animateBackdrop(shown: Bool) {
        guard let coordinator = presentedViewController.transitionCoordinator,
              coordinator.transitionDuration > 0 else {
            setBackdropShown(shown)
            return
        }
        UIView.animate(withDuration: coordinator.transitionDuration, delay: 0, options: .curveLinear) { [self] in
            setBackdropShown(shown)
        }
    }

    /// Removes the backdrop if the presentation was cancelled.
    override func presentationTransitionDidEnd(_ completed: Bool) {
        super.presentationTransitionDidEnd(completed)
        if !completed {
            removeBackdrop()
        }
    }

    /// Clears the blur and dimming alongside the sheet's departure.
    override func dismissalTransitionWillBegin() {
        super.dismissalTransitionWillBegin()
        animateBackdrop(shown: false)
    }

    /// Removes the backdrop once the sheet has gone.
    override func dismissalTransitionDidEnd(_ completed: Bool) {
        super.dismissalTransitionDidEnd(completed)
        if completed {
            removeBackdrop()
        }
    }

    /// Keeps the backdrop and the sheet in place as the screen resizes, rotates, or folds.
    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        guard let containerView else { return }
        blurView.frame = containerView.bounds
        dimmingView.frame = containerView.bounds
        presentedView?.frame = frameOfPresentedViewInContainerView
    }

    /// Resizes the sheet when the flow measures a new size, such as after a text size change.
    override func preferredContentSizeDidChange(forChildContentContainer container: UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        guard let containerView, presentedView?.window != nil else { return }
        UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            containerView.setNeedsLayout()
            containerView.layoutIfNeeded()
        }
    }
}
