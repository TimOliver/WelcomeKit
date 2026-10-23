//
//  WelcomeListView.swift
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

/// A vertical list of rows at their measured heights, whose entrance grows each row's
/// background from its leading edge one after another, fading its content in as it grows.
///
/// The list draws each row's rounded background and animates it; the cell's content fills the
/// row and fades in over it. Use `WelcomeMedia.list(_:)` for rows made from `WelcomeMediaItem`s,
/// or build the list yourself with custom content:
///
/// ```swift
/// WelcomeMedia { appearance in
///     WelcomeListView(cells: sources.map { WelcomeCell(content: SourceRow($0)) },
///                     appearance: appearance)
/// }
/// ```
@MainActor
public final class WelcomeListView: UIView, WelcomeMediaView {

    // MARK: - Content

    /// The rows, from top to bottom.
    private let rows: [WelcomeListRowView]

    // MARK: - Layout Constants

    /// The space between neighboring rows.
    private static let spacing: CGFloat = 12

    // MARK: - Entrance Constants

    /// How long each row's background takes to fade in as it starts growing.
    private static let backgroundFadeDuration: TimeInterval = 0.19

    /// How long each row's background takes to grow across the row.
    private static let growDuration: TimeInterval = 0.52

    /// How far into the row's growth its content starts fading in.
    private static let contentDelay: TimeInterval = 0.15

    /// How long each row's content takes to fade in.
    private static let contentFadeDuration: TimeInterval = 0.26

    /// The delay between one row starting and the next.
    private static let stagger: TimeInterval = 0.075

    /// How long the rows take to fade in together with Reduce Motion on.
    private static let reducedFadeDuration: TimeInterval = 0.3

    // MARK: - Creation

    /// Creates a list of rows styled from the flow's appearance.
    /// - Parameters:
    ///   - cells: The rows' contents and styles, from top to bottom.
    ///   - appearance: The flow's appearance, which supplies the rows' default fill.
    public init(cells: [WelcomeCell], appearance: WelcomeAppearance) {
        rows = cells.map { WelcomeListRowView(cell: $0, appearance: appearance) }
        super.init(frame: .zero)

        rows.forEach(addSubview)
    }

    /// Creates a list of the built-in rows, each showing an item's image on a tinted tile
    /// beside its title and subtitle.
    /// - Parameters:
    ///   - items: The rows to display, from top to bottom.
    ///   - appearance: The flow's appearance, which supplies the rows' colors.
    public convenience init(items: [WelcomeMediaItem], appearance: WelcomeAppearance) {
        self.init(cells: items.map { WelcomeCell(content: WelcomeListItemView(item: $0, appearance: appearance)) },
                  appearance: appearance)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(cells:appearance:)")
    }

    // MARK: - Sizing and Layout

    /// Widens the rows beside the text so most descriptions fit on one line, while leaving the
    /// title room to wrap onto just two.
    public var minimumWidthBesideText: CGFloat { 312 }

    /// Measures each row independently so longer descriptions can wrap naturally.
    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        let rowSize = CGSize(width: size.width, height: .greatestFiniteMagnitude)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(rowSize).height }
        return CGSize(width: size.width, height: height + CGFloat(max(0, rows.count - 1)) * Self.spacing)
    }

    /// Places the rows at their measured heights with a consistent gap between them.
    public override func layoutSubviews() {
        super.layoutSubviews()

        let rowSize = CGSize(width: bounds.width, height: .greatestFiniteMagnitude)
        var y: CGFloat = 0

        // Stack each row at its measured height, below the one before it.
        for row in rows {
            let height = row.sizeThatFits(rowSize).height
            row.frame = CGRect(x: 0, y: y, width: bounds.width, height: height)
            y += height + Self.spacing
        }
    }

    // MARK: - Entrance

    /// Hides every row, with its background collapsed to the leading edge, ready to grow.
    public func prepareForEntrance() {
        for row in rows {
            row.isCollapsed = true
            row.backgroundView.alpha = 0
            row.contentViews.forEach { $0.alpha = 0 }
        }
    }

    /// Grows each row's background across the row, one after another from the top, while its
    /// content fades in partway through. Animating the background's width, rather than masking
    /// the row, keeps its corners round without an off-screen render pass.
    /// Reduce Motion fades every row in together, at its full width.
    public func playEntrance(reducingMotion: Bool) {
        guard !reducingMotion else {
            for row in rows {
                row.isCollapsed = false
                row.layoutIfNeeded()
            }
            UIView.animate(withDuration: Self.reducedFadeDuration, delay: 0, options: [.allowUserInteraction]) {
                for row in self.rows {
                    row.backgroundView.alpha = 1
                    row.contentViews.forEach { $0.alpha = 1 }
                }
            }
            return
        }

        for (index, row) in rows.enumerated() {
            let delay = Double(index) * Self.stagger

            // The background appears as a square at the leading edge, then stretches across the row.
            UIView.animate(withDuration: Self.backgroundFadeDuration, delay: delay, options: [.allowUserInteraction]) {
                row.backgroundView.alpha = 1
            }
            UIView.animate(withDuration: Self.growDuration, delay: delay, usingSpringWithDamping: 0.9,
                           initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                row.isCollapsed = false
                row.layoutIfNeeded()
            }

            // The content fades in while the background is still growing beneath it.
            UIView.animate(withDuration: Self.contentFadeDuration, delay: delay + Self.contentDelay,
                           options: [.allowUserInteraction]) {
                row.contentViews.forEach { $0.alpha = 1 }
            }
        }
    }
}
