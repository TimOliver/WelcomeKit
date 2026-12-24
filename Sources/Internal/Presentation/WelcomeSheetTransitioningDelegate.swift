//
//  WelcomeSheetTransitioningDelegate.swift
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

/// UIKit can attach a form sheet to the bottom edge even at regular widths.
/// This presentation keeps the flow centred whenever there is room for a floating sheet.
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
        WelcomeSheetAnimator(isPresenting: false, timing: .dismissal(of: dismissed))
    }
}

