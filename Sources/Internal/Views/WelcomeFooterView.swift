//
//  WelcomeFooterView.swift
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

/// Groups the page indicator and primary button above a blurred background that appears only
/// while page content flows beneath them. The group can also sit along the top edge when the
/// camera places a compact control row there. Touches outside the controls pass through to the page.
@MainActor
internal final class WelcomeFooterView: UIView {

    // MARK: - Background

    /// Whether the blurred background is shown.
    private(set) var showsBackground = false

    /// The blur shown while content flows beneath the footer.
    private let blur = UIBlurEffect(style: .systemThinMaterial)

    /// Shows the blur by setting its effect rather than its opacity, which would render the
    /// blur incorrectly. Without an effect, the view draws nothing.
    private let background = UIVisualEffectView(effect: nil)

    // MARK: - Creation

    /// Creates a footer whose background starts hidden.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Add the background as a purely decorative layer that ignores touches and VoiceOver.
        background.isUserInteractionEnabled = false
        background.isAccessibilityElement = false
        background.accessibilityIdentifier = "welcome.footer.background"
        addSubview(background)
    }

    /// The footer is only created in code.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(frame:)")
    }

    // MARK: - Background Visibility

    /// Shows or hides the blurred background, blurring it in or out when animated.
    /// - Parameters:
    ///   - shows: Whether the background should be shown.
    ///   - animated: Whether to animate the blur's appearance.
    func setShowsBackground(_ shows: Bool, animated: Bool) {
        guard shows != showsBackground else { return }
        showsBackground = shows

        // Swap the blur effect in or out, rather than fading the view's opacity.
        let update = { [self] in
            background.effect = shows ? blur : nil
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

    // MARK: - Layout and Hit Testing

    /// Keeps the background behind the controls, filling the footer.
    override func layoutSubviews() {
        super.layoutSubviews()

        sendSubviewToBack(background)
        background.frame = bounds
    }

    /// Returns a control under the touch, or `nil` so the page beneath can scroll.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let view = super.hitTest(point, with: event)
        return view === self ? nil : view
    }
}
