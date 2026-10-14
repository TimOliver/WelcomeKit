//
//  WelcomeEntranceBlurView.swift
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

/// A live Gaussian blur over the page that clears as the entrance animation plays.
/// Unlike a snapshot, it blurs the page's elements while they fade and move beneath it.
@MainActor
internal final class WelcomeEntranceBlurView: UIVisualEffectView {

    // MARK: - Creation

    /// Creates a fully blurred, noninteractive view.
    init() {
        // The regular style keeps its tint in a separate view that can be hidden, whereas
        // the material styles fold their tint into the blur's own filters.
        super.init(effect: UIBlurEffect(style: .regular))
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    /// The blur view is only created in code.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init()")
    }

    // MARK: - Animation

    /// Animates the blur radius down to zero. Call inside an animation block.
    func clear() {
        effect = nil
    }

    // MARK: - Layout

    /// Hides the effect's tint so only the blur remains.
    override func layoutSubviews() {
        super.layoutSubviews()
        hideTint()
    }

    /// Hides the effect's tint layer, leaving the blur itself visible.
    ///
    /// UIKit doesn't expose the tint separately, so this relies on its structure: the blur is
    /// drawn by a subview with no background color, and the tint by a plain colored subview.
    /// Matching on the background color rather than private class names means a future change
    /// to that structure leaves a faint tint visible instead of breaking the blur.
    private func hideTint() {
        for subview in subviews where subview !== contentView && subview.backgroundColor != nil {
            subview.isHidden = true
        }
    }
}

