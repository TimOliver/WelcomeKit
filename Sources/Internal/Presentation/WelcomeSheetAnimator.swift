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

/// The flow zooms and fades as one rounded surface, both full screen and in a sheet.
/// The app behind it zooms in step. Reduce Motion keeps only the short fade.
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

    /// The departing flow softens as the app behind it comes into focus.
    private static let dismissalBlurRadius: CGFloat = 36

    // MARK: - Creation

    /// Whether this animates the flow in, rather than out.
    private let isPresenting: Bool

    private let timing: Timing

    /// Pairs a transition direction with the timing shared by the flow and its backdrop.
    init(isPresenting: Bool, timing: Timing = .standard) {
        self.timing = timing
        self.isPresenting = isPresenting
    }

    // MARK: - Transition

    /// Dismissal releases the app as soon as the sheet fades away. Only the app's zoom continues.
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        isPresenting && !UIAccessibility.isReduceMotionEnabled ? timing.duration : timing.fadeDuration
    }

    /// Animates the rounded surface and restores the original layer state on completion or cancellation.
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
        let container = context.containerView

        // An arriving flow is added to the container at its final frame and laid out before animating.
        if isPresenting {
            view.frame = context.finalFrame(for: controller)
            container.addSubview(view)
            view.layoutIfNeeded()
        }

        let originalAlpha = view.alpha
        let layer = view.layer
        let originalGroupOpacity = layer.allowsGroupOpacity
        let flow = controller as? WelcomeViewController
        flow?.isZooming = !reducesMotion
        let departingView = isPresenting || reducesMotion ? nil : view

        // Older UIKit needs explicit corner animations only for full-screen zooms.
        let corners: [UIView]
        if #unavailable(iOS 26.0), !reducesMotion, view.frame == container.bounds, view.safeAreaInsets.bottom > 0 {
            corners = flow?.roundedSurfaces ?? []
        } else {
            corners = []
        }

        // Start an arriving flow hidden, or prepare a departing one for a clean fade.
        if isPresenting {
            view.alpha = 0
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
            if let departingView {
                departingView.blurRadius = 0
                layer.removeAnimation(forKey: "transform")
                for surface in corners { surface.layer.removeAnimation(forKey: "cornerRadius") }
            }
            flow?.isZooming = false
            view.alpha = originalAlpha
            if !isPresenting {
                layer.allowsGroupOpacity = originalGroupOpacity
            }
            context.completeTransition(completed)
        }

        // The fade runs at a constant rate either way, and finishes before the zoom settles.
        let fade = UIViewPropertyAnimator(duration: timing.fadeDuration, curve: .linear) { [isPresenting] in
            view.alpha = isPresenting ? originalAlpha : 0
        }

        // Let UIKit remove the modal container as soon as it stops drawing over the app.
        // Reduce Motion uses only the fade in either direction.
        if !isPresenting || reducesMotion {
            fade.addCompletion { _ in completion() }
        }
        // The transparent parent lets the blur spread beyond the rounded background.
        departingView?.setBlurRadiusAnimated(radius: Self.dismissalBlurRadius,
                                            duration: timing.fadeDuration, timing: .linear)
        fade.startAnimation()
        guard !reducesMotion else { return }
        animateZoom(on: view, cornerSurfaces: corners, completion: completion)
    }

    /// Run the full spring on arrival. On dismissal the fade owns completion and stops the sheet's zoom.
    private func animateZoom(on view: UIView, cornerSurfaces: [UIView], completion: @escaping () -> Void) {
        // UIKit can cut a spring with initial velocity short. Drive both transforms directly
        // with Core Animation so the flow keeps moving in step with the backdrop.
        let originalTransform = view.transform
        let shrunk = CGAffineTransform(scaleX: Self.flowScale, y: Self.flowScale)
        let small = originalTransform.concatenating(shrunk)
        let start = isPresenting ? small : originalTransform
        let end = isPresenting ? originalTransform : small
        let zoom = timing.springAnimation(keyPath: "transform")
        zoom.fromValue = NSValue(caTransform3D: CATransform3DMakeAffineTransform(start))
        zoom.toValue = NSValue(caTransform3D: CATransform3DMakeAffineTransform(end))

        CATransaction.begin()
        if isPresenting { CATransaction.setCompletionBlock(completion) }
        // Keep the model at full size so UIKit resolves concentric corners against the window
        // even as the presentation layer shrinks. The view is fully transparent by the end.
        view.layer.add(zoom, forKey: "transform")

        // Older UIKit has no window corner geometry. Estimate rounding from the bottom inset
        // only during a full-screen zoom so the resting view always covers the display.
        if !cornerSurfaces.isEmpty {
            let radius = view.safeAreaInsets.bottom
            let corners = timing.springAnimation(keyPath: "cornerRadius")
            corners.fromValue = isPresenting ? radius : 0
            corners.toValue = isPresenting ? 0 : radius
            for surface in cornerSurfaces {
                surface.layer.add(corners, forKey: "cornerRadius")
            }
        }
        CATransaction.commit()
    }
}
