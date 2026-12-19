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

    /// The accent color used for the primary button and the switches of options that are on.
    /// Defaults to `nil`, inheriting the host view or window's tint color.
    /// Supply a color to override the inherited tint for this welcome flow.
    /// Back and Skip always use the system label color, like bar buttons, rather than this tint.
    public var tintColor: UIColor? = nil

    /// The shared background color behind every page and control. Defaults to the system background color.
    public var backgroundColor: UIColor = .systemBackground

    /// The fill for grid cards, list rows and options. Defaults to the secondary system background.
    /// When customizing the page background, choose a fill that remains distinct in both appearances.
    public var secondaryBackgroundColor: UIColor = .secondarySystemBackground
    
    /// The color of page headings, option titles, and the current page indicator.
    /// Defaults to the primary label color.
    public var titleColor: UIColor = .label

    /// The color of body text and option details.
    /// Defaults to the secondary label color.
    public var bodyColor: UIColor = .secondaryLabel

    /// The color of captions, and, partly transparent, of inactive page indicators.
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

    /// The maximum width of the page content, in points. Defaults to 520.
    /// Narrower displays reduce the content width to fit the available space.
    public var maximumContentWidth: CGFloat = 520

    // MARK: - Creation

    /// Creates an appearance using an inherited tint and the default system colors, fonts, and content width.
    public init() {}
}

