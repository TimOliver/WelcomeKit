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


import UIKit

/// Opens and closes the flow the way the Home Screen opens and closes an app. Arriving, the flow
/// zooms up from noticeably smaller on a quick spring while it fades in; leaving, it shrinks back
/// on the same spring while it fades out. The presentation controller zooms the app behind the
/// flow in and out on that spring too, so both move as one gesture. A sheet scales as a whole;
/// full-screen presentations scale only their content over a stationary background.
/// Reduce Motion keeps only the fade.
@MainActor
internal final class WelcomeSheetAnimator: NSObject, UIViewControllerAnimatedTransitioning {

    // MARK: - Timing

    /// The stiffness of the spring the flow and the app behind it zoom on, with a mass of one.
    /// A stiffer spring is quicker.
    private static let springStiffness: CGFloat = 250

    /// The damping that brings that spring to rest as fast as possible without overshooting.
    private static let springDamping: CGFloat = 2 * springStiffness.squareRoot()

    /// How long the zoom takes to settle, and so how long the flow takes to arrive and to leave.
    static let duration: TimeInterval = springAnimation(keyPath: "transform").settlingDuration

    /// How long the flow takes to fade in and out, at a constant rate. The fade finishes while the
    /// spring is still easing to rest, so the flow is never see-through as it settles.
    static let fadeDuration: TimeInterval = 0.25

    /// The scale the flow zooms up from and shrinks back to.
    static let flowScale: CGFloat = 0.8

    /// The scale the app behind the flow is zoomed in to while the flow is on screen.
    static let backdropScale: CGFloat = 1.1

    /// The zoom's spring for UIKit's view animations.
    static func springTiming() -> UISpringTimingParameters {
        UISpringTimingParameters(mass: 1, stiffness: springStiffness, damping: springDamping,
                                 initialVelocity: .zero)
    }

    /// The same spring for a layer property UIKit doesn't animate itself, lasting until it settles.
    static func springAnimation(keyPath: String) -> CASpringAnimation {
        let animation = CASpringAnimation(keyPath: keyPath)
        animation.mass = 1
        animation.stiffness = springStiffness
        animation.damping = springDamping
        animation.duration = animation.settlingDuration
        return animation
    }

    // MARK: - Creation

    /// Whether this animates the flow in, rather than out.
    private let isPresenting: Bool

    init(isPresenting: Bool) {
        self.isPresenting = isPresenting
    }

    // MARK: - Transition

    /// Arrival and departure both last as long as the zoom takes to settle.
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        Self.duration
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
        let shrunk = CGAffineTransform(scaleX: Self.flowScale, y: Self.flowScale)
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
                animatedView.transform = originalTransform.concatenating(shrunk)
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

        // The fade runs at a constant rate either way, and finishes before the zoom settles.
        let fade = UIViewPropertyAnimator(duration: Self.fadeDuration, curve: .linear) { [isPresenting] in
            setVisible(isPresenting)
        }

        // With Reduce Motion the fade is the whole transition, so its end completes it.
        guard !reducesMotion else {
            fade.addCompletion { _ in completion() }
            fade.startAnimation()
            return
        }

        // Otherwise the flow zooms on the spring it shares with the app behind it, which is the
        // last thing to come to rest, and so completes the transition.
        let zoom = UIViewPropertyAnimator(duration: 0, timingParameters: Self.springTiming())
        zoom.addAnimations { [isPresenting] in
            animatedView.transform = isPresenting ? originalTransform : originalTransform.concatenating(shrunk)
        }
        zoom.addCompletion { _ in completion() }
        fade.startAnimation()
        zoom.startAnimation()
    }
}
