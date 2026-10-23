//
//  ContentSourceRow.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// A descriptive content source with a colored symbol and Dynamic Type labels.
@MainActor
final class ContentSourceRow: UIView {

    // MARK: - Private Properties

    /// The colored symbol tile at the leading edge of the row.
    private let icon: UIImageView

    /// The content source's name.
    private let titleLabel: UILabel

    /// The explanation beneath the source's name.
    private let subtitleLabel: UILabel

    // MARK: - View Creation

    /// Creates one informational row; the example does not perform an import when tapped.
    /// - Parameters:
    ///   - title: The name of the content source.
    ///   - subtitle: A short explanation of the source's content.
    ///   - symbol: The SF Symbol name used to illustrate the source.
    ///   - color: The background color of the symbol's tile.
    init(title: String, subtitle: String, symbol: String, color: UIColor) {
        // Create a fixed-size symbol and Dynamic Type labels from the source's content.
        icon = UIImageView(image: UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        ))
        titleLabel = .example(title, style: .headline, color: .white)
        subtitleLabel = .example(subtitle, style: .subheadline, color: ExampleTheme.secondary)
        super.init(frame: .zero)

        // Style the row as a rounded card.
        backgroundColor = ExampleTheme.card
        layer.cornerRadius = 17

        // Keep the symbol tile fixed while allowing the descriptive text to wrap.
        icon.tintColor = .white
        icon.contentMode = .center
        icon.backgroundColor = color
        icon.layer.cornerRadius = 12
        [icon, titleLabel, subtitleLabel].forEach(addSubview)

        // Combine the source and its explanation into a single VoiceOver stop.
        isAccessibilityElement = true
        accessibilityLabel = "\(title). \(subtitle)"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Fits the wrapped labels beside the fixed-size symbol tile.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let textSize = CGSize(width: max(0, size.width - 86), height: .greatestFiniteMagnitude)
        let titleHeight = ceil(titleLabel.sizeThatFits(textSize).height)
        let subtitleHeight = ceil(subtitleLabel.sizeThatFits(textSize).height)
        return CGSize(width: size.width, height: max(44, titleHeight + 3 + subtitleHeight) + 28)
    }

    /// Centers the symbol and text vertically, with the symbol at the reading direction's leading edge.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Measure the labels in the space left beside the symbol tile.
        let textWidth = max(0, bounds.width - 86)
        let textSize = CGSize(width: textWidth, height: .greatestFiniteMagnitude)
        let titleHeight = ceil(titleLabel.sizeThatFits(textSize).height)
        let subtitleHeight = ceil(subtitleLabel.sizeThatFits(textSize).height)
        let textHeight = titleHeight + 3 + subtitleHeight

        // Swap the symbol and text sides for right-to-left, and center the text vertically.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let iconX = isRightToLeft ? bounds.width - 58 : 14
        let textX: CGFloat = isRightToLeft ? 14 : 72
        let textY = (bounds.height - textHeight) / 2

        // Center the 44-point tile in the row, with the subtitle just below the title.
        icon.frame = CGRect(x: iconX, y: (bounds.height - 44) / 2, width: 44, height: 44)
        titleLabel.frame = CGRect(x: textX, y: textY, width: textWidth, height: titleHeight)
        subtitleLabel.frame = CGRect(x: textX, y: titleLabel.frame.maxY + 3,
                                     width: textWidth, height: subtitleHeight)
    }
}
