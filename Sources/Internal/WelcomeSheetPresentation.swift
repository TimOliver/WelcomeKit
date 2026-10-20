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
}

/// Centers the presented flow over the app at its preferred content size, within the screen's
/// safe area, and dims the app behind it. The flow rounds its own corners.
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

    /// Fades the dimming in alongside the sheet's arrival.
    override func presentationTransitionWillBegin() {
        super.presentationTransitionWillBegin()
        guard let containerView else { return }
        dimmingView.frame = containerView.bounds
        containerView.insertSubview(dimmingView, at: 0)

        // VoiceOver stays within the sheet, like a system sheet.
        presentedView?.accessibilityViewIsModal = true

        guard let coordinator = presentedViewController.transitionCoordinator else {
            dimmingView.alpha = 1
            return
        }
        coordinator.animate { [dimmingView] _ in dimmingView.alpha = 1 }
    }

    /// Removes the dimming if the presentation was cancelled.
    override func presentationTransitionDidEnd(_ completed: Bool) {
        super.presentationTransitionDidEnd(completed)
        if !completed {
            dimmingView.removeFromSuperview()
        }
    }

    /// Fades the dimming out alongside the sheet's departure.
    override func dismissalTransitionWillBegin() {
        super.dismissalTransitionWillBegin()
        guard let coordinator = presentedViewController.transitionCoordinator else {
            dimmingView.alpha = 0
            return
        }
        coordinator.animate { [dimmingView] _ in dimmingView.alpha = 0 }
    }

    /// Removes the dimming once the sheet has gone.
    override func dismissalTransitionDidEnd(_ completed: Bool) {
        super.dismissalTransitionDidEnd(completed)
        if completed {
            dimmingView.removeFromSuperview()
        }
    }

    /// Keeps the dimming and the sheet in place as the screen resizes, rotates, or folds.
    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        guard let containerView else { return }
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
