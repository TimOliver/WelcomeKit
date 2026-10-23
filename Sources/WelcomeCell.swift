//
//  WelcomeCell.swift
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

/// The look of the card or row a grid or list draws behind one of its cells.
public struct WelcomeCellStyle {

    // MARK: - Public Properties

    /// The card or row's fill, or `nil` for the appearance's `secondaryBackgroundColor`.
    public var backgroundColor: UIColor?

    /// The card or row's corner radius, or `nil` for the grid or list's own.
    public var cornerRadius: CGFloat?

    // MARK: - Creation

    /// Creates a style.
    /// - Parameters:
    ///   - backgroundColor: The card or row's fill. Defaults to `nil`, for the appearance's
    ///     `secondaryBackgroundColor`.
    ///   - cornerRadius: The card or row's corner radius. Defaults to `nil`, for the grid or
    ///     list's own.
    public init(backgroundColor: UIColor? = nil, cornerRadius: CGFloat? = nil) {
        self.backgroundColor = backgroundColor
        self.cornerRadius = cornerRadius
    }

    /// The grid or list's own look.
    public static let standard = WelcomeCellStyle()
}

/// One cell of a grid or list: a content view, and the style of the card or row drawn behind it.
///
/// The grid or list owns the card or row, so it can zoom or grow it as the page arrives, and
/// fades the content in over it. The content is any view that sizes itself for a width in
/// `sizeThatFits(_:)` and follows Dynamic Type. It fills the card or row, so it supplies its own
/// padding. `WelcomeGridItemView` and `WelcomeListItemView` are the built-in contents.
@MainActor
public struct WelcomeCell {

    // MARK: - Public Properties

    /// The view inside the card or row.
    public var content: UIView

    /// The look of the card or row behind the content.
    public var style: WelcomeCellStyle

    // MARK: - Creation

    /// Creates a cell.
    /// - Parameters:
    ///   - content: The view inside the card or row.
    ///   - style: The look of the card or row. Defaults to the grid or list's own.
    public init(content: UIView, style: WelcomeCellStyle = .standard) {
        self.content = content
        self.style = style
    }
}
