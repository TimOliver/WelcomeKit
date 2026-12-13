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

/// The flow and the app behind it zoom together. A sheet scales as a whole, while full-screen
/// presentations scale only their content over a stationary background. Reduce Motion keeps
/// only the short fade.
@MainActor
internal final class WelcomeSheetAnimator: NSObject, UIViewControllerAnimatedTransitioning {

    // MARK: - Timing

    /// Keeps the flow and backdrop in sync for the whole transition.
    struct Timing {
        static let standard = Timing(initialVelocity: 8, fadeDuration: 0.18)
        static let completion = Timing(initialVelocity: 5, fadeDuration: 0.35)

        /// Give the app a slower reveal only after Get Started.
        @MainActor
        static func dismissal(of controller: UIViewController) -> Timing {
            guard let flow = controller as? WelcomeViewController, flow.didComplete,
                  !UIAccessibility.isReduceMotionEnabled else { return .standard }
            return .completion
        }

        private let initialVelocity: CGFloat
        let fadeDuration: TimeInterval
        var duration: TimeInterval { springAnimation(keyPath: "transform").duration }

        /// Start at the critically damped spring's natural frequency so the zoom moves
        /// fastest at the first frame and eases out without overshooting.
        func springAnimation(keyPath: String) -> CASpringAnimation {
            let animation = CASpringAnimation(keyPath: keyPath)
            animation.mass = 1
            animation.stiffness = initialVelocity * initialVelocity
            animation.damping = 2 * initialVelocity
            animation.initialVelocity = initialVelocity
            animation.duration = animation.settlingDuration
            return animation
        }
    }

    /// The flow travels twice as far in scale as the app behind it, creating parallax.
    static let flowScale: CGFloat = 0.6

    /// The scale the app behind the flow is zoomed in to while the flow is on screen.
    static let backdropScale: CGFloat = 1.2

    // MARK: - Creation

    /// Whether this animates the flow in, rather than out.
    private let isPresenting: Bool

    private let timing: Timing

    init(isPresenting: Bool, timing: Timing = .standard) {
        self.timing = timing
        self.isPresenting = isPresenting
    }

    // MARK: - Transition

    /// Reduce Motion finishes with the fade because there is no zoom to settle.
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        UIAccessibility.isReduceMotionEnabled ? timing.fadeDuration : timing.duration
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

        // Start an arriving flow hidden, or prepare a departing one for a clean fade.
        if isPresenting {
            setVisible(false)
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
        let fade = UIViewPropertyAnimator(duration: timing.fadeDuration, curve: .linear) { [isPresenting] in
            setVisible(isPresenting)
        }

        // With Reduce Motion the fade is the whole transition, so its end completes it.
        guard !reducesMotion else {
            fade.addCompletion { _ in completion() }
            fade.startAnimation()
            return
        }

        // UIKit can cut a spring with initial velocity short. Drive both transforms directly
        // with Core Animation so the flow keeps moving in step with the backdrop.
        let small = originalTransform.concatenating(shrunk)
        let start = isPresenting ? small : originalTransform
        let end = isPresenting ? originalTransform : small
        let zoom = timing.springAnimation(keyPath: "transform")
        zoom.fromValue = NSValue(caTransform3D: CATransform3DMakeAffineTransform(start))
        zoom.toValue = NSValue(caTransform3D: CATransform3DMakeAffineTransform(end))

        fade.startAnimation()
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        animatedView.transform = end
        layer.add(zoom, forKey: "transform")
        CATransaction.commit()
    }
}
