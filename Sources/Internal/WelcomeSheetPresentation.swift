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

    /// UIKit only asks for this with the `.custom` style. Without an adaptation delegate, the
    /// presentation never adapts, and covers compact windows itself, preserving its backdrop.
    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?,
                                source: UIViewController) -> UIPresentationController? {
        WelcomeSheetPresentationController(presentedViewController: presented, presenting: presenting)
    }

    /// The flow zooms and fades into place as it's presented, whether as a sheet or full screen.
    func animationController(forPresented presented: UIViewController, presenting: UIViewController,
                             source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        WelcomeSheetAnimator(isPresenting: true)
    }

    /// The flow shrinks and fades away as it's dismissed.
    func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        WelcomeSheetAnimator(isPresenting: false)
    }
}

/// Zooms the flow in from slightly smaller, decelerating as it lands, while it fades in. A sheet
/// scales as a whole; full-screen presentations scale only their content over a stationary
/// background. Dismissal shrinks and fades at a steady rate, then lingers while the app behind
/// it comes back into focus. Reduce Motion keeps only the fade.
@MainActor
internal final class WelcomeSheetAnimator: NSObject, UIViewControllerAnimatedTransitioning {

    /// How long the flow takes to zoom and fade in, and to shrink and fade out.
    static let duration: TimeInterval = 0.45

    /// How long the app behind a dismissed sheet takes to come back into focus. The sheet's own
    /// shrink and fade finish well within it, so the app is revealed at an unhurried pace.
    static let backdropClearDuration: TimeInterval = 1.0

    /// The scale the flow starts from and shrinks back to.
    private static let restingScale: CGFloat = 0.95

    /// Whether this animates the flow in, rather than out.
    private let isPresenting: Bool

    init(isPresenting: Bool) {
        self.isPresenting = isPresenting
    }

    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        guard !isPresenting else { return Self.duration }

        // A system presentation, which a host can ask for, has no backdrop to reveal, so its
        // dismissal ends with the flow.
        if let from = transitionContext?.viewController(forKey: .from),
           !(from.presentationController is WelcomeSheetPresentationController) {
            return Self.duration
        }
        return Self.backdropClearDuration
    }

    func animateTransition(using context: any UIViewControllerContextTransitioning) {
        // Find the flow's controller and view, whichever direction it's moving.
        let key: UITransitionContextViewControllerKey = isPresenting ? .to : .from
        guard let controller = context.viewController(forKey: key),
              let view = context.view(forKey: isPresenting ? .to : .from) ?? controller.view else {
            context.completeTransition(false)
            return
        }

        // Gather the shared values both directions of the animation use.
        let reducesMotion = UIAccessibility.isReduceMotionEnabled
        let resting = CGAffineTransform(scaleX: Self.restingScale, y: Self.restingScale)
        let container = context.containerView
        let frame = isPresenting ? context.finalFrame(for: controller) : view.frame

        // An arriving flow is added to the container at its final frame and laid out before animating.
        if isPresenting {
            view.frame = frame
            container.addSubview(view)
            view.layoutIfNeeded()
        }

        // A host can request the system's full-screen presentation, which removes the app's
        // view while the flow is visible. Put it back before the fade starts revealing it.
        var restoredPresenter: UIView?
        if !isPresenting, controller.modalPresentationStyle == .fullScreen,
           let destination = context.viewController(forKey: .to),
           let destinationView = context.view(forKey: .to) ?? destination.view,
           destinationView.superview == nil {
            destinationView.frame = context.finalFrame(for: destination)
            container.insertSubview(destinationView, at: 0)
            restoredPresenter = destinationView
        }

        // The full-screen background never scales. It fades independently of the
        // transparent content, which can flatten for dismissal without including the background.
        let welcomeController = controller as? WelcomeViewController
        let content = frame == container.bounds
            ? welcomeController?.presentationContentView : nil
        let background = content != nil ? welcomeController?.presentationBackgroundView : nil
        let animatedView = content ?? view

        // Record the original state, so it can be restored however the transition ends.
        let originalBackgroundAlpha = background?.alpha ?? 1
        let originalAlpha = animatedView.alpha
        let originalTransform = animatedView.transform
        let layer = animatedView.layer
        let originalGroupOpacity = layer.allowsGroupOpacity

        // Shows or hides the animated view and its background together.
        let setVisible = { (visible: Bool) in
            animatedView.alpha = visible ? originalAlpha : 0
            background?.alpha = visible ? originalBackgroundAlpha : 0
        }

        // Start an arriving flow hidden and shrunk, or prepare a departing one for a clean fade.
        if isPresenting {
            setVisible(false)
            if !reducesMotion {
                animatedView.transform = originalTransform.concatenating(resting)
            }
        } else {
            // Composite overlapping artwork and controls together before applying the fade.
            layer.allowsGroupOpacity = true
        }

        // Restore the persistent hierarchy on success and cancellation alike. The same flow
        // may appear again after an interrupted presentation or a cancelled dismissal.
        let completion = { [isPresenting] in
            // Remove whichever views don't belong on screen after this outcome.
            let completed = !context.transitionWasCancelled
            if !completed {
                restoredPresenter?.removeFromSuperview()
            }
            if isPresenting != completed {
                view.removeFromSuperview()
            }

            // Return the animated view to its original state before handing control back to UIKit.
            animatedView.transform = originalTransform
            setVisible(true)
            if !isPresenting {
                layer.allowsGroupOpacity = originalGroupOpacity
            }
            context.completeTransition(completed)
        }

        guard isPresenting else {
            // Leaving, the flow shrinks and fades at a constant rate, finishing early within a
            // transition that lasts as long as the backdrop takes to clear behind it.
            let total = transitionDuration(using: context)

            // Keyframe calculation mode controls interpolation, not the overall timing curve.
            // The property animator makes the entire timeline linear, including the zoom.
            let animator = UIViewPropertyAnimator(duration: total, curve: .linear)
            animator.addAnimations {
                UIView.animateKeyframes(withDuration: total, delay: 0, options: [.calculationModeLinear]) {
                    UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: Self.duration / total) {
                        setVisible(false)
                        if !reducesMotion {
                            animatedView.transform = originalTransform.concatenating(resting)
                        }
                    }
                }
            }
            animator.addCompletion { _ in completion() }
            animator.startAnimation()
            return
        }

        // Arriving fades in at a constant rate, and the fade's end completes the transition.
        let fadeAnimator = UIViewPropertyAnimator(duration: Self.duration, curve: .linear)
        fadeAnimator.addAnimations {
            setVisible(true)
        }
        fadeAnimator.addCompletion { _ in completion() }
        fadeAnimator.startAnimation()

        // Arriving decelerates into place.
        if !reducesMotion {
            UIView.animate(withDuration: Self.duration, delay: 0, options: .curveEaseOut) {
                animatedView.transform = originalTransform
            }
        }
    }
}

/// Centers the presented flow over the app at its preferred content size, within the screen's
/// safe area, or covers the screen where the width is compact, and blurs and dims the app behind
/// it either way. The flow rounds its own corners.
@MainActor
internal final class WelcomeSheetPresentationController: UIPresentationController {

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

        // Where the width is compact, as on a phone, the flow covers the screen, keeping the
        // blurred app behind it for its arrival and departure.
        if containerView.traitCollection.horizontalSizeClass == .compact {
            return bounds
        }

        // Otherwise, fit the flow's preferred size within the safe area, as close to center as possible.
        let space = WelcomeSheetLayout.Space(bounds: bounds,
                                            safeBounds: bounds.inset(by: containerView.safeAreaInsets))
        return space.frame(for: presentedViewController.preferredContentSize)
    }

    /// Blurs and dims the app alongside the sheet's arrival.
    override func presentationTransitionWillBegin() {
        super.presentationTransitionWillBegin()
        guard let containerView else { return }

        // Insert the blur and dimming beneath the sheet, starting clear so they can animate in.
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
    /// The coordinator doesn't report the animator's duration from here, so this uses it directly.
    private func animateBackdrop(shown: Bool) {
        guard presentedViewController.transitionCoordinator?.isAnimated == true else {
            setBackdropShown(shown)
            return
        }

        // Arrival matches the flow's fade, while departure lasts as long as the backdrop takes to clear.
        let duration = shown ? WelcomeSheetAnimator.duration : WelcomeSheetAnimator.backdropClearDuration
        UIView.animate(withDuration: duration, delay: 0, options: .curveLinear) { [self] in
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

        // Stretch the backdrop over the container and move the sheet to its new frame.
        blurView.frame = containerView.bounds
        dimmingView.frame = containerView.bounds
        presentedView?.frame = frameOfPresentedViewInContainerView

        // Window-relative sizing can change even while the sheet still fits its old frame.
        presentedView?.setNeedsLayout()
    }

    /// Resizes the sheet when the flow measures a new size, such as after a text size change.
    override func preferredContentSizeDidChange(forChildContentContainer container: UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        guard let containerView, presentedView?.window != nil else { return }

        // Animate the container's next layout pass, so the sheet glides to its new size.
        UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            containerView.setNeedsLayout()
            containerView.layoutIfNeeded()
        }
    }
}
