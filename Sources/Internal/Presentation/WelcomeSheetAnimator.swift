//
//  WelcomeSheetAnimator.swift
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

    /// Arrival lasts as long as the zoom and fade; departure lasts as long as the backdrop takes to clear.
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        isPresenting ? Self.duration : Self.backdropClearDuration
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

