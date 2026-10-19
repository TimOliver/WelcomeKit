//
//  WelcomePresentationAdapter.swift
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

/// Presents the welcome flow as a form sheet where the width is regular, such as on iPad or an
/// unfolded iPhone Duo, and full screen where it's compact, such as on a phone or the Duo's outer
/// screen. UIKit consults it at presentation and whenever the size class changes, so folding or
/// resizing while the flow is on screen moves between the two.
@MainActor
internal final class WelcomePresentationAdapter: NSObject, UIAdaptivePresentationControllerDelegate {

    /// The style the host set on the controller. The presentation controller is fixed once
    /// created, so a full-screen request is honored here instead.
    var requestedStyle: UIModalPresentationStyle = .formSheet

    /// Returns the style for the environment the flow is about to be presented in.
    func adaptivePresentationStyle(for controller: UIPresentationController,
                                   traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        switch requestedStyle {
        case .fullScreen, .overFullScreen:
            return requestedStyle
        default:
            return traitCollection.horizontalSizeClass == .compact ? .fullScreen : .none
        }
    }
}
