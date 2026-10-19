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

    /// The key under which the clearing animation is added to the layer.
    private static let entranceBlurAnimationKey = "welcome.entranceBlur"

    /// The key path through which BlurUIKit's filter exposes its radius to Core Animation.
    private static let entranceBlurRadiusKeyPath = "filters.gaussianBlur.inputRadius"

    /// The name BlurUIKit gives its filter, used to remove it without touching any others.
    private static let entranceBlurFilterName = "gaussianBlur"

    /// Blurs the view by the supplied radius, ready for the entrance to clear it.
    /// - Parameter radius: The gaussian blur radius, in points.
    func prepareEntranceBlur(radius: CGFloat) {
        blurRadius = radius
    }

    /// Animates the blur to zero at an even pace, like the fade it accompanies.
    /// Does nothing if the view was not prepared with a blur.
    /// - Parameters:
    ///   - duration: How long the blur takes to clear.
    ///   - delay: How long to hold the blurred start before it begins clearing.
    func clearEntranceBlur(over duration: TimeInterval, after delay: TimeInterval) {
        let radius = blurRadius
        guard radius > 0 else { return }

        // Rest at zero now, and animate the presentation from the blurred start.
        blurRadius = 0
        let animation = CABasicAnimation(keyPath: Self.entranceBlurRadiusKeyPath)
        animation.fromValue = radius
        animation.toValue = 0
        animation.duration = duration
        animation.beginTime = CACurrentMediaTime() + delay
        animation.fillMode = .backwards
        // BlurUIKit's ease-out spreads the visible sharpening across the fade, where a linear
        // radius would look like it holds and then snaps sharp at the end.
        animation.timingFunction = .blurEaseOut
        layer.add(animation, forKey: Self.entranceBlurAnimationKey)
    }

    /// Removes the blur and its animation. A filter at zero radius would still cost an
    /// offscreen pass, so the filter itself is dropped, leaving any other filters in place.
    func removeEntranceBlur() {
        layer.removeAnimation(forKey: Self.entranceBlurAnimationKey)

        guard let filters = layer.filters, !filters.isEmpty else { return }
        let remaining = filters.filter { filter in
            guard let object = filter as? NSObject, object.responds(to: Selector(("name"))) else { return true }
            return object.value(forKey: "name") as? String != Self.entranceBlurFilterName
        }
        layer.filters = remaining.isEmpty ? nil : remaining
    }
}
