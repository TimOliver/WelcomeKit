//
//  UIView+EntranceBlur.swift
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

/// Blurs one element of a page for the entrance animation using BlurUIKit's layer filter,
/// clears it in step with the element's fade, and removes the filter once the entrance ends.
extension UIView {

    /// Blurs the view by the supplied radius, ready for the entrance to clear it.
    /// - Parameter radius: The gaussian blur radius, in points.
    func prepareEntranceBlur(radius: CGFloat) {
        blurRadius = radius
    }

    /// Animates the blur to zero at an even pace, like the fade it accompanies, holding the
    /// blurred start until the delay passes. Does nothing if the view was not prepared with a blur.
    /// BlurUIKit keeps the filter until the blur has cleared, then drops it.
    /// - Parameters:
    ///   - duration: How long the blur takes to clear.
    ///   - delay: How long to hold the blurred start before it begins clearing.
    func clearEntranceBlur(over duration: TimeInterval, after delay: TimeInterval) {
        guard blurRadius > 0 else { return }

        // BlurUIKit's ease-out spreads the visible sharpening across the fade, where a linear
        // radius would look like it holds and then snaps sharp at the end.
        setBlurRadiusAnimated(radius: 0, duration: duration, delay: delay, timing: .easeOut)
    }

    /// Removes the blur and its animation at once, as when the entrance is interrupted.
    func removeEntranceBlur() {
        blurRadius = 0
    }
}
