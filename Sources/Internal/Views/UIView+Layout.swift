//
//  UIView+Layout.swift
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

extension UIView {

    /// Positions the view using its bounds and center, which stay valid while the
    /// entrance animation offsets it with a transform. Assigning `frame` to a
    /// transformed view gives undefined results.
    /// - Parameter frame: The view's untransformed frame in its superview.
    func setLayoutFrame(_ frame: CGRect) {
        bounds.size = frame.size
        center = CGPoint(x: frame.midX, y: frame.midY)
    }
}

extension CGRect {

    /// Mirrors a frame laid out left to right across its container, for a right-to-left interface.
    /// Every layout places its views left to right first, then mirrors them in one step here.
    /// - Parameters:
    ///   - container: The region the frame was laid out in, sharing the frame's coordinate space.
    ///   - isRightToLeft: Whether to mirror the frame. The frame is returned unchanged otherwise.
    /// - Returns: The frame at the same distance from the container's right edge as it was from its left.
    func mirrored(in container: CGRect, when isRightToLeft: Bool) -> CGRect {
        guard isRightToLeft else { return self }
        return CGRect(x: container.minX + container.maxX - maxX, y: minY, width: width, height: height)
    }
}

