//
//  WelcomeAppearance.swift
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

/// The colors, base fonts, and content width used to present a welcome flow.
/// Fonts are scaled by WelcomeKit for the current Dynamic Type size.
@MainActor
public struct WelcomeAppearance {

    // MARK: - Public Properties

    /// The accent color used for the primary button, page indicator, and selected options.
    /// Defaults to the system blue color.
    public var tintColor: UIColor = .systemBlue

    /// The background color of the controller and its pages. Defaults to the system background color.
    public var backgroundColor: UIColor = .systemBackground

    /// The color of page headings and option titles. Defaults to the primary label color.
    public var titleColor: UIColor = .label

    /// The color of body text, option details, and secondary navigation controls.
    /// Defaults to the secondary label color.
    public var bodyColor: UIColor = .secondaryLabel

    /// The color of captions, unselected option indicators, and inactive page indicators.
    /// Defaults to the secondary label color.
    public var captionColor: UIColor = .secondaryLabel

    /// The foreground color of the primary navigation button. Defaults to white.
    public var buttonTextColor: UIColor = .white

    /// The unscaled page heading font. Defaults to a bold 34-point system font.
    /// WelcomeKit scales this font using the large title text style.
    public var titleFont: UIFont = .systemFont(ofSize: 34, weight: .bold)

    /// The unscaled font for body text and option titles. Defaults to a 17-point system font.
    /// WelcomeKit scales this font using the body text style.
    public var bodyFont: UIFont = .systemFont(ofSize: 17)

    /// The unscaled font for captions and option details. Defaults to a 13-point system font.
    /// WelcomeKit scales this font using the footnote text style.
    public var captionFont: UIFont = .systemFont(ofSize: 13)

    /// The maximum width of the page content, in points. Defaults to 560.
    /// Narrower displays reduce the content width to fit the available space.
    public var maximumContentWidth: CGFloat = 560

    // MARK: - Creation

    /// Creates an appearance using the default system colors, fonts, and content width.
    public init() {}
}

/// The navigation titles displayed by the welcome controller.
/// Omitted titles use WelcomeKit's bundled translations, falling back to English.
/// Supply individual titles to override the defaults with the host's own copy.
public struct WelcomeStrings {

    // MARK: - Public Properties

    /// The title of the button that returns to the previous page.
    public var back: String

    /// The title of the button that exits the flow before the final page.
    public var skip: String

    /// The title of the primary button on pages before the final page.
    public var `continue`: String

    /// The title of the primary button that completes the flow on the final page.
    public var getStarted: String

    // MARK: - Creation

    /// Creates navigation titles using the app's language and WelcomeKit's bundled translations.
    /// Explicit values are used as supplied, including empty strings.
    /// - Parameters:
    ///   - back: The previous-page button title. Defaults to the localized equivalent of "Back".
    ///   - skip: The exit button title. Defaults to the localized equivalent of "Skip".
    ///   - continue: The next-page button title. Defaults to the localized equivalent of "Continue".
    ///   - getStarted: The completion button title. Defaults to the localized equivalent of "Get Started".
    public init(back: String = WelcomeLocalization.string("Back", fallback: "Back"),
                skip: String = WelcomeLocalization.string("Skip", fallback: "Skip"),
                continue: String = WelcomeLocalization.string("Continue", fallback: "Continue"),
                getStarted: String = WelcomeLocalization.string("Get Started", fallback: "Get Started")) {
        self.back = back
        self.skip = skip
        self.continue = `continue`
        self.getStarted = getStarted
    }
}
