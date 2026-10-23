//
//  WelcomeGridCardView.swift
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

/// One rounded card in a grid, drawn behind the cell's content, which fills it.
@MainActor
internal final class WelcomeGridCardView: UIView {

    /// The cell's content, which supplies its own padding.
    let content: UIView

    /// The corner radius a cell gets unless its style chooses one.
    private static let cornerRadius: CGFloat = 16

    /// Creates a card for a cell, styled from its cell's style and the flow's appearance.
    /// - Parameters:
    ///   - cell: The content and the card's style.
    ///   - appearance: The flow's appearance, which supplies the default fill.
    init(cell: WelcomeCell, appearance: WelcomeAppearance) {
        content = cell.content
        super.init(frame: .zero)

        backgroundColor = cell.style.backgroundColor ?? appearance.secondaryBackgroundColor
        layer.cornerRadius = cell.style.cornerRadius ?? Self.cornerRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true
        addSubview(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(cell:appearance:)")
    }

    /// The content's height at a width.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let height = content.sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: size.width, height: ceil(height))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        content.frame = bounds
    }
}
