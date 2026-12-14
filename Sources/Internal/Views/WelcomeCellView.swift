//
//  WelcomeCellView.swift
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

/// One rounded card in a grid or row in a list, drawn behind the cell's content, which fills it.
/// The background is a separate view, so the list's entrance can grow it from the leading edge
/// by animating its width, without masking the cell. The grid zooms the whole cell instead.
@MainActor
internal final class WelcomeCellView: UIView {

    // MARK: - Content Views

    /// The rounded background behind the cell's content.
    let backgroundView = UIView()

    /// The cell's content, which supplies its own padding.
    let content: UIView

    // MARK: - Entrance State

    /// Whether the background is collapsed to a square at the leading edge, ready for the list's
    /// entrance to grow it across the row. Animate a change by laying out in an animation block.
    var isCollapsed = false {
        didSet {
            guard isCollapsed != oldValue else { return }
            setNeedsLayout()
        }
    }

    // MARK: - Creation

    /// Creates the view for a cell, filled with its color or the appearance's secondary background,
    /// and rounded to its corner radius or the grid or list's own.
    init(cell: WelcomeCell, appearance: WelcomeAppearance, defaultCornerRadius: CGFloat) {
        content = cell.content
        super.init(frame: .zero)

        backgroundView.backgroundColor = cell.backgroundColor ?? appearance.secondaryBackgroundColor
        backgroundView.layer.cornerRadius = cell.cornerRadius ?? defaultCornerRadius
        backgroundView.layer.cornerCurve = .continuous
        addSubview(backgroundView)
        addSubview(content)
    }

    /// A cell requires its live content view and the surrounding media's styling.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(cell:appearance:defaultCornerRadius:)")
    }

    // MARK: - Sizing and Layout

    /// The content's height at a width.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let height = content.sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: size.width, height: ceil(height))
    }

    /// Fills the cell with the content, with the background collapsed to a square at the
    /// reading direction's leading edge while the list's entrance waits to grow it.
    override func layoutSubviews() {
        super.layoutSubviews()

        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let backgroundWidth = isCollapsed ? min(bounds.width, bounds.height) : bounds.width
        backgroundView.frame = CGRect(x: 0, y: 0, width: backgroundWidth, height: bounds.height)
            .mirrored(in: bounds, when: isRightToLeft)
        content.frame = bounds
    }
}
