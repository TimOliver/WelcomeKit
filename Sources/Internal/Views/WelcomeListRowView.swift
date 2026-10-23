//
//  WelcomeListRowView.swift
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

/// One rounded row in a list, drawn behind the cell's content, which fills it. The background
/// is a separate view, so the entrance can grow it from the leading edge by animating its
/// width, without masking the row.
@MainActor
internal final class WelcomeListRowView: UIView {

    // MARK: - Content Views

    /// The rounded background behind the row's content.
    let backgroundView = UIView()

    /// The cell's content, which supplies its own padding.
    let content: UIView

    /// The views the entrance fades in over the growing background.
    var contentViews: [UIView] { [content] }

    /// The corner radius a cell gets unless its style chooses one.
    private static let cornerRadius: CGFloat = 17

    // MARK: - Entrance State

    /// Whether the background is collapsed to a square at the leading edge, ready for the
    /// entrance to grow it across the row. Animate a change by laying out in an animation block.
    var isCollapsed = false {
        didSet {
            guard isCollapsed != oldValue else { return }
            setNeedsLayout()
        }
    }

    // MARK: - Creation

    /// Creates a row for a cell, styled from its cell's style and the flow's appearance.
    /// - Parameters:
    ///   - cell: The content and the row's style.
    ///   - appearance: The flow's appearance, which supplies the default fill.
    init(cell: WelcomeCell, appearance: WelcomeAppearance) {
        content = cell.content
        super.init(frame: .zero)

        backgroundView.backgroundColor = cell.style.backgroundColor ?? appearance.secondaryBackgroundColor
        backgroundView.layer.cornerRadius = cell.style.cornerRadius ?? Self.cornerRadius
        backgroundView.layer.cornerCurve = .continuous
        addSubview(backgroundView)
        addSubview(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(cell:appearance:)")
    }

    // MARK: - Sizing and Layout

    /// The content's height at a width.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let height = content.sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: size.width, height: ceil(height))
    }

    /// Fills the row with the content, with the background collapsed to a square at the
    /// reading direction's leading edge while the entrance waits to grow it.
    override func layoutSubviews() {
        super.layoutSubviews()

        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let backgroundWidth = isCollapsed ? min(bounds.width, bounds.height) : bounds.width
        backgroundView.frame = CGRect(x: 0, y: 0, width: backgroundWidth, height: bounds.height)
            .mirrored(in: bounds, when: isRightToLeft)
        content.frame = bounds
    }
}
