//
//  FeatureGridView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Displays a two-by-two grid of illustrative features described by the welcome flow.
/// Its height comes from `sizeThatFits(_:)`, which WelcomeKit measures by default.
@MainActor
final class FeatureGridView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The cards in reading order, arranged in two equal-width columns.
    private let cards = [
        FeatureCard(title: "Organize", subtitle: "Find your focus", symbol: "square.grid.2x2"),
        FeatureCard(title: "Create", subtitle: "Try a fresh idea", symbol: "pencil.and.outline"),
        FeatureCard(title: "Explore", subtitle: "Discover more", symbol: "safari"),
        FeatureCard(title: "Share", subtitle: "Make it a team effort", symbol: "person.2")
    ]

    // MARK: - View Creation

    /// Creates feature cards whose labels determine their height at the available width.
    override init(frame: CGRect) {
        super.init(frame: frame)

        cards.forEach(addSubview)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Keeps each card wide enough beside the text that its title stays on one line.
    var minimumWidthBesideText: CGFloat { 360 }

    /// Measures both rows using the taller card in each pair.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let heights = rowHeights(for: size.width)
        return CGSize(width: size.width, height: heights[0] + 12 + heights[1])
    }

    /// Keeps the columns equal and mirrors their reading order for right-to-left layouts.
    override func layoutSubviews() {
        super.layoutSubviews()

        // The cards fill the width so their outer edges line up with the page's text.
        let width = max(0, (bounds.width - 12) / 2)
        let heights = rowHeights(for: bounds.width)
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        var y: CGFloat = 0

        // Place each row of cards below the last, swapping the columns for right-to-left.
        for row in 0..<2 {
            for column in 0..<2 {
                let displayedColumn = isRightToLeft ? 1 - column : column
                let x = CGFloat(displayedColumn) * (width + 12)
                cards[row * 2 + column].frame = CGRect(x: x, y: y, width: width, height: heights[row])
            }
            y += heights[row] + 12
        }
    }

    /// Returns the natural height of each row after reserving the outer and column spacing.
    private func rowHeights(for width: CGFloat) -> [CGFloat] {
        let cardSize = CGSize(width: max(0, (width - 12) / 2), height: .greatestFiniteMagnitude)
        return (0..<2).map { row in
            max(cards[row * 2].sizeThatFits(cardSize).height,
                cards[row * 2 + 1].sizeThatFits(cardSize).height)
        }
    }
}
