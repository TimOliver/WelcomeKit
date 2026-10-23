//
//  FeatureCard.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// A single feature and its description, presented as one accessible element.
@MainActor
final class FeatureCard: UIView {

    // MARK: - Private Properties

    /// The decorative symbol above the feature's name.
    private let symbol: UIImageView

    /// The feature name displayed prominently on the card.
    private let titleLabel: UILabel

    /// The explanation beneath the feature name.
    private let subtitleLabel: UILabel

    // MARK: - View Creation

    /// Creates a card for one feature using labels that scale with Dynamic Type.
    /// - Parameters:
    ///   - title: The feature name shown prominently on the card.
    ///   - subtitle: The short description beneath the feature name.
    ///   - symbol: The SF Symbol name used to illustrate the feature.
    init(title: String, subtitle: String, symbol: String) {
        // Create the symbol and Dynamic Type labels from the feature's content.
        self.symbol = UIImageView(image: UIImage(systemName: symbol))
        titleLabel = .example(title, style: .headline, color: .white)
        subtitleLabel = .example(subtitle, style: .caption1, color: ExampleTheme.secondary)
        super.init(frame: .zero)

        // Style the card as a rounded, subtly outlined tile.
        backgroundColor = ExampleTheme.card
        layer.cornerRadius = 16
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 0.18, alpha: 1).cgColor

        // Tone the symbol down to grey, so the feature's name stands out.
        self.symbol.tintColor = UIColor(white: 0.60, alpha: 1)
        self.symbol.contentMode = .scaleAspectFit
        [self.symbol, titleLabel, subtitleLabel].forEach(addSubview)

        // Read the feature and description together instead of focusing each label.
        isAccessibilityElement = true
        accessibilityLabel = "\(title), \(subtitle)"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Includes the symbol, wrapped text, and the card's vertical padding.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let textSize = CGSize(width: max(0, size.width - 28), height: .greatestFiniteMagnitude)
        let titleHeight = ceil(titleLabel.sizeThatFits(textSize).height)
        let subtitleHeight = ceil(subtitleLabel.sizeThatFits(textSize).height)
        return CGSize(width: size.width, height: 16 + 30 + 12 + titleHeight + 3 + subtitleHeight + 16)
    }

    /// Positions the symbol above the text, preserving the card's leading edge in either direction.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Measure the labels inside the card's 14-point side padding, and find the symbol's leading edge.
        let width = max(0, bounds.width - 28)
        let textSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        let titleHeight = ceil(titleLabel.sizeThatFits(textSize).height)
        let subtitleHeight = ceil(subtitleLabel.sizeThatFits(textSize).height)
        let symbolX = effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - 40 : 14

        // Stack the symbol, title, and subtitle from the top of the card.
        symbol.frame = CGRect(x: symbolX, y: 16, width: 26, height: 30)
        titleLabel.frame = CGRect(x: 14, y: 58, width: width, height: titleHeight)
        subtitleLabel.frame = CGRect(x: 14, y: titleLabel.frame.maxY + 3, width: width, height: subtitleHeight)
    }
}
