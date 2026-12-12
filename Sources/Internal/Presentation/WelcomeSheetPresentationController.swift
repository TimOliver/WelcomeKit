//
//  WelcomeSheetPresentationController.swift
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

/// Centers the presented flow over the app at its preferred content size, within the screen's
/// safe area, or covers the screen where the width is compact. Either way it blurs and dims the
/// app behind it, and zooms that app in for as long as the flow is on screen, the way the Home
/// Screen zooms while an app is open. The flow rounds its own corners.
@MainActor
internal final class WelcomeSheetPresentationController: UIPresentationController {

    /// Dims the app behind the sheet. Taps on it do nothing, since the flow can't be dismissed
    /// without an outcome.
    private let dimmingView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor { traits in
            // Light Mode needs less dimming than Dark Mode to set the sheet apart from the app.
            UIColor.black.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.4 : 0.25)
        }
        view.alpha = 0
        return view
    }()

    /// How far the app behind the sheet is blurred, in points.
    private static let backdropBlurRadius: CGFloat = 10

    /// Blurs the app behind the sheet. Only its blur is used; the dimming above it darkens the app.
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))

    /// Sets the blur and dimming behind the sheet, animating when called inside an animation.
    private func setBackdropShown(_ shown: Bool) {
        blurView.blurEffectRadius = shown ? Self.backdropBlurRadius : 0
        dimmingView.alpha = shown ? 1 : 0
    }

    private func removeBackdrop() {
        blurView.removeFromSuperview()
        dimmingView.removeFromSuperview()
    }

    // MARK: - Backdrop Zoom

    /// The key of the animation that zooms the app behind the flow.
    static let backdropZoomAnimationKey = "WelcomeKit.backdropZoom"

    /// The presenting view's sublayer transform from before the flow zoomed it, restored as the
    /// flow leaves, or `nil` while the app isn't zoomed.
    private var originalBackdropTransform: CATransform3D?

    /// Zooms the app behind the flow in, or back out to where it was, on the spring the flow's own
    /// zoom uses when animated. Reduce Motion leaves the app at its normal size.
    ///
    /// The zoom scales the presenting view's sublayers rather than the view itself. A transform on
    /// the view would make UIKit resize it wrongly when the window rotates or resizes behind the
    /// flow; scaling its contents leaves its frame, layout, and safe area untouched.
    private func setBackdropZoomed(_ zoomed: Bool, animated: Bool) {
        let layer = presentingViewController.view.layer

        // Find where the zoom is heading: in from the resting transform, or back out to it.
        let target: CATransform3D
        if zoomed {
            guard originalBackdropTransform == nil, !UIAccessibility.isReduceMotionEnabled else { return }
            originalBackdropTransform = layer.sublayerTransform
            let scale = WelcomeSheetAnimator.backdropScale
            target = CATransform3DScale(layer.sublayerTransform, scale, scale, 1)
        } else {
            guard let original = originalBackdropTransform else { return }
            originalBackdropTransform = nil
            target = original
        }

        // Start from wherever the app appears right now, so a zoom caught partway carries on smoothly.
        if animated {
            let spring = WelcomeSheetAnimator.springAnimation(keyPath: "sublayerTransform")
            spring.fromValue = NSValue(caTransform3D: layer.presentation()?.sublayerTransform ?? layer.sublayerTransform)
            spring.toValue = NSValue(caTransform3D: target)
            layer.add(spring, forKey: Self.backdropZoomAnimationKey)
        } else {
            layer.removeAnimation(forKey: Self.backdropZoomAnimationKey)
        }
        layer.sublayerTransform = target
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

    /// Blurs, dims, and zooms the app in alongside the sheet's arrival.
    override func presentationTransitionWillBegin() {
        super.presentationTransitionWillBegin()
        guard let containerView else { return }

        // Report the sheet's interface level before it first draws, so it arrives in the right colors.
        updateInterfaceLevel()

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

    /// Brings the backdrop in or out with the transition: the app zooms on the flow's own spring,
    /// while the blur and dimming change at a constant rate over the same time, rather than with
    /// the transition coordinator's easing. BlurUIKit paces the blur's radius itself.
    /// The coordinator doesn't report the animator's duration from here, so this uses it directly.
    private func animateBackdrop(shown: Bool) {
        let animated = presentedViewController.transitionCoordinator?.isAnimated == true
        setBackdropZoomed(shown, animated: animated)
        guard animated else {
            setBackdropShown(shown)
            return
        }

        // The blur and dimming take as long as the zoom takes to settle.
        UIView.animate(withDuration: WelcomeSheetAnimator.duration, delay: 0, options: .curveLinear) { [self] in
            setBackdropShown(shown)
        }
    }

    /// Whether the flow has finished arriving and hasn't started to leave. Only then does a new
    /// measured size animate.
    private var isSettled = false

    /// Removes the backdrop if the presentation was cancelled.
    override func presentationTransitionDidEnd(_ completed: Bool) {
        super.presentationTransitionDidEnd(completed)
        isSettled = completed
        if !completed {
            setBackdropZoomed(false, animated: false)
            removeBackdrop()
        }
    }

    /// Clears the blur and dimming alongside the sheet's departure.
    override func dismissalTransitionWillBegin() {
        super.dismissalTransitionWillBegin()
        isSettled = false
        animateBackdrop(shown: false)
    }

    /// Removes the backdrop once the sheet has gone, or puts it back if the dismissal was cancelled.
    override func dismissalTransitionDidEnd(_ completed: Bool) {
        super.dismissalTransitionDidEnd(completed)
        if completed {
            removeBackdrop()
        } else {
            setBackdropZoomed(true, animated: false)
            setBackdropShown(true)
            isSettled = true
        }
    }

    /// Keeps the backdrop and the sheet in place as the screen resizes, rotates, or folds.
    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        guard let containerView else { return }

        // A resize can move the flow between floating and covering the screen, changing its level.
        updateInterfaceLevel()

        // Stretch the backdrop over the container and move the sheet to its new frame.
        blurView.frame = containerView.bounds
        dimmingView.frame = containerView.bounds
        presentedView?.frame = frameOfPresentedViewInContainerView

        // Window-relative sizing can change even while the sheet still fits its old frame.
        presentedView?.setNeedsLayout()
    }

    /// Marks a floating sheet as elevated above the app, like a system form sheet, so dynamic colors
    /// such as the system backgrounds use their lighter, elevated shades of black in Dark Mode and
    /// the sheet stands apart from the dimmed app behind it. Covering the screen, the flow keeps
    /// the base level. The level changes only when the flow moves between the two.
    private func updateInterfaceLevel() {
        guard let containerView else { return }
        let isFloating = containerView.traitCollection.horizontalSizeClass != .compact
        let level: UIUserInterfaceLevel = isFloating ? .elevated : .base
        guard overrideTraitCollection?.userInterfaceLevel != level else { return }
        overrideTraitCollection = UITraitCollection(userInterfaceLevel: level)
    }

    /// Resizes the sheet when the flow measures a new size, such as after a text size change.
    override func preferredContentSizeDidChange(forChildContentContainer container: UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        guard let containerView, presentedView?.window != nil else { return }

        // The flow measures its pages during its first layout, as it arrives. Its views have no
        // size yet, so animating then would grow each of them from nothing, even in a presentation
        // without animation, such as at launch. Until the flow has arrived, it just takes the new size.
        //
        // A size that follows the window, rather than the flow's own content, also isn't animated
        // here. The window settles through several sizes and safe areas as an app launches, which
        // would otherwise show as the sheet growing into place, and when the window rotates or
        // resizes later, the sheet's next layout already runs inside the system's own animation.
        let followsWindow = (presentedViewController as? WelcomeViewController)?.isResizingSheetForWindow ?? false
        guard isSettled, !followsWindow else {
            containerView.setNeedsLayout()
            return
        }

        // Animate the container's next layout pass, so the sheet glides to its new size.
        UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            containerView.setNeedsLayout()
            containerView.layoutIfNeeded()
        }
    }
}
