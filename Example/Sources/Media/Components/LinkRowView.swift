//
//  LinkRowView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// A custom row for the content page's list: a link preview, with the site's symbol beside
/// its title and address and an arrow for opening it. It shows a `WelcomeListView` cell with
/// content of its own, which the list still grows into view like its built-in rows.
@MainActor
final class LinkRowView: UIView {

    // MARK: - Content Views

    /// The site's symbol, on a round tile.
    private let symbolView = UIImageView(image: UIImage(systemName: "link"))

    /// The link's name.
    private let titleLabel = UILabel.example("Links", style: .headline, color: .label)

    /// The link's address, in a monospaced font so it reads as one.
    private let addressLabel: UILabel = {
        let label = UILabel.example("ideas.example.com", style: .footnote, color: ExampleTheme.secondary)
        label.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .monospacedSystemFont(ofSize: 13, weight: .regular))
        label.lineBreakMode = .byTruncatingMiddle
        label.numberOfLines = 1
        return label
    }()

    /// The arrow that suggests the link opens elsewhere.
    private let arrowView = UIImageView(image: UIImage(systemName: "arrow.up.right"))

    // MARK: - Layout Constants

    /// The space between the row's edges and its content.
    private static let padding: CGFloat = 14

    /// The width and height of the symbol's tile.
    private static let tileSize: CGFloat = 44

    /// The space between the tile, the text, and the arrow.
    private static let spacing: CGFloat = 14

    /// The space between the title and the address.
    private static let addressSpacing: CGFloat = 3

    /// The width reserved for the arrow.
    private static let arrowWidth: CGFloat = 20

    // MARK: - Creation

    /// Creates the row, drawing its symbol and arrow in the example's green.
    init() {
        super.init(frame: .zero)

        symbolView.tintColor = .white
        symbolView.contentMode = .center
        symbolView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        symbolView.backgroundColor = .systemGreen
        symbolView.layer.cornerRadius = Self.tileSize / 2

        arrowView.tintColor = .systemGreen
        arrowView.contentMode = .center
        arrowView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 15, weight: .bold)

        [symbolView, titleLabel, addressLabel, arrowView].forEach(addSubview)

        // Read the link as one element, with the arrow's meaning in words.
        isAccessibilityElement = true
        accessibilityLabel = "Links. Inspiration from around the web"
        accessibilityTraits = .link
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Sizing and Layout

    /// Fits the text beside the tile and the arrow, never shorter than the tile.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let text = measureText(width: textWidth(for: size.width))
        return CGSize(width: size.width, height: max(Self.tileSize, text.total) + Self.padding * 2)
    }

    /// Centers the tile, text, and arrow vertically, mirroring the row for right-to-left.
    override func layoutSubviews() {
        super.layoutSubviews()

        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        func mirrored(_ frame: CGRect) -> CGRect {
            isRightToLeft ? CGRect(x: bounds.width - frame.maxX, y: frame.minY, width: frame.width, height: frame.height) : frame
        }

        symbolView.frame = mirrored(CGRect(x: Self.padding, y: (bounds.height - Self.tileSize) / 2,
                                           width: Self.tileSize, height: Self.tileSize))
        arrowView.frame = mirrored(CGRect(x: bounds.width - Self.padding - Self.arrowWidth,
                                          y: (bounds.height - Self.arrowWidth) / 2,
                                          width: Self.arrowWidth, height: Self.arrowWidth))

        let width = textWidth(for: bounds.width)
        let text = measureText(width: width)
        let textX = Self.padding + Self.tileSize + Self.spacing
        let titleFrame = CGRect(x: textX, y: (bounds.height - text.total) / 2, width: width, height: text.title)
        titleLabel.frame = mirrored(titleFrame)
        addressLabel.frame = mirrored(CGRect(x: textX, y: titleFrame.maxY + Self.addressSpacing,
                                             width: width, height: text.address))
    }

    /// The width left for the text between the tile and the arrow.
    private func textWidth(for width: CGFloat) -> CGFloat {
        max(0, width - Self.padding * 2 - Self.tileSize - Self.spacing * 2 - Self.arrowWidth)
    }

    /// Measures the title and address at a width.
    private func measureText(width: CGFloat) -> (title: CGFloat, address: CGFloat, total: CGFloat) {
        let size = CGSize(width: width, height: .greatestFiniteMagnitude)
        let title = ceil(titleLabel.sizeThatFits(size).height)
        let address = ceil(addressLabel.sizeThatFits(size).height)
        return (title, address, title + Self.addressSpacing + address)
    }
}
