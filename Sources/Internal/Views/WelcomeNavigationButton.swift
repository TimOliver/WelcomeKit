//
//  WelcomeNavigationButton.swift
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

/// Measures wrapped navigation titles and positions the optional icon on the leading edge.
internal final class WelcomeNavigationButton: UIButton {

    /// Returns the space needed for the title and icon while keeping a minimum 44-point tap target.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        guard size.width > 0 else { return .zero }

        let imageSize = currentImage?.size ?? .zero
        let imageSpacing: CGFloat = imageSize.width > 0 ? 4 : 0
        let titleWidth = max(1, size.width - imageSize.width - imageSpacing)
        let titleSize = titleLabel?.sizeThatFits(
            CGSize(width: titleWidth, height: .greatestFiniteMagnitude)) ?? .zero
        return CGSize(width: min(size.width, max(44, ceil(imageSize.width + imageSpacing + titleSize.width))),
                      height: max(44, ceil(max(imageSize.height, titleSize.height))))
    }

    /// Centers the measured content inside the tap target without relying on UIButton's single-line sizing.
    override func layoutSubviews() {
        super.layoutSubviews()

        let imageSize = currentImage?.size ?? .zero
        let imageSpacing: CGFloat = imageSize.width > 0 ? 4 : 0
        let availableWidth = max(0, bounds.width - imageSize.width - imageSpacing)
        let measuredTitle = titleLabel?.sizeThatFits(
            CGSize(width: max(1, availableWidth), height: .greatestFiniteMagnitude)) ?? .zero
        let titleSize = CGSize(width: min(availableWidth, ceil(measuredTitle.width)),
                               height: ceil(measuredTitle.height))
        let contentWidth = imageSize.width + imageSpacing + titleSize.width
        let contentX = bounds.midX - contentWidth / 2
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft

        imageView?.frame = CGRect(x: isRightToLeft ? contentX + titleSize.width + imageSpacing : contentX,
                                  y: bounds.midY - imageSize.height / 2,
                                  width: imageSize.width, height: imageSize.height)
        titleLabel?.frame = CGRect(x: isRightToLeft ? contentX : contentX + imageSize.width + imageSpacing,
                                   y: bounds.midY - titleSize.height / 2,
                                   width: titleSize.width, height: titleSize.height)
    }
}
