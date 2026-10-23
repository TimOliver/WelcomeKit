//
//  WelcomeBarBackgroundView.swift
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

/// Blurs content beneath the controls when it reaches their row. The background is decorative;
/// controls remain siblings above it, and empty space passes touches through to the page.
@MainActor
internal final class WelcomeBarBackgroundView: UIVisualEffectView {

    // MARK: - Background

    /// Whether the blurred background is shown.
    private var showsBackground = false

    /// Setting the effect, rather than fading opacity, keeps the background blur rendering correctly.
    private let blur = UIBlurEffect(style: .systemThinMaterial)

    // MARK: - Creation

    /// Creates a purely decorative background, initially clear.
    init() {
        super.init(effect: nil)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityIdentifier = "welcome.footer.background"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init().")
    }

    // MARK: - Background Visibility

    /// Shows or hides the blurred background, blurring it in or out when animated.
    /// - Parameters:
    ///   - shows: Whether the background should be shown.
    ///   - animated: Whether to animate the blur's appearance.
    func setShowsBackground(_ shows: Bool, animated: Bool) {
        guard shows != showsBackground else { return }
        showsBackground = shows

        let update = { [self] in
            effect = shows ? blur : nil
        }

        // Blur the background in or out over a short linear animation, or apply it at once.
        if animated {
            UIView.animate(withDuration: 0.25, delay: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear],
                           animations: update)
        } else {
            update()
        }
    }
}
