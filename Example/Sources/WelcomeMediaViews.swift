//
//  WelcomeMediaViews.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Aligns the example's illustrated app icon with the leading edge of the welcome page's text.
@MainActor
final class AppIconMediaView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The icon's side length above the text, in points.
    private static let side: CGFloat = 148

    /// The largest the icon grows beside the text in landscape, where it has a column to itself.
    private static let sideBySideMaximumSide: CGFloat = 200

    /// The neutral app tile, assembled entirely within the example target.
    private let icon = AppTileView()

    // MARK: - View Creation

    /// Creates the icon container and its surrounding accent glow.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Surround the icon with a soft, evenly spread accent glow.
        addSubview(icon)
        icon.layer.shadowColor = ExampleTheme.accent.cgColor
        icon.layer.shadowOpacity = 0.2
        icon.layer.shadowRadius = 32
        icon.layer.shadowOffset = .zero

        // Expose the illustration as one image, without its decorative subviews.
        isAccessibilityElement = true
        accessibilityLabel = "WelcomeKit example app icon"
        accessibilityTraits = .image
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Places the icon at the leading edge, matching the text below it in either reading direction.
    /// The glow is drawn outside the view's bounds, so the region needs no extra room for it.
    override func layoutSubviews() {
        super.layoutSubviews()

        // The page sizes the view to the icon's preferred size, so fill the shorter dimension.
        let side = min(bounds.width, bounds.height)
        let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - side : 0
        icon.frame = CGRect(x: x, y: 0, width: side, height: side)
        icon.layer.shadowPath = UIBezierPath(roundedRect: icon.bounds, cornerRadius: side * 0.24).cgPath
    }

    /// Reserves exactly the icon's height, so the title sits the page's standard gap below it.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        min(Self.side, width)
    }

    /// Above the text, takes only the icon's width, so a page short on height can rise into the
    /// navigation row without meeting Skip.
    func preferredWidth(fitting width: CGFloat) -> CGFloat {
        min(Self.side, width)
    }

    /// Beside the text in landscape, grows larger but stays within the column and the screen's
    /// height, taking only its own size so it sits centered in its column.
    func preferredSize(fitting size: CGSize) -> CGSize {
        let side = max(0, min(Self.sideBySideMaximumSide, size.width, size.height))
        return CGSize(width: side, height: side)
    }
}

/// A neutral app tile with a gradient and a native symbol, kept inside the example target.
@MainActor
private final class AppTileView: UIView {

    // MARK: - Private Properties

    /// The diagonal color transition beneath the app symbol.
    private let gradient = CAGradientLayer()

    /// A simple grid symbol that represents a collection of ideas.
    private let symbol = UIImageView(image: UIImage(systemName: "square.grid.2x2.fill"))

    // MARK: - View Creation

    /// Creates an app tile without requiring a bundled image asset.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Run the gradient diagonally from the top-left corner, behind the symbol.
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        layer.insertSublayer(gradient, at: 0)

        // Draw the symbol in white, scaled to fit without distortion.
        symbol.tintColor = .white
        symbol.contentMode = .scaleAspectFit
        addSubview(symbol)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Keeps the symbol centered inside the rounded gradient tile.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Round the tile in proportion to its size, resolve its colors, and inset the symbol.
        let side = min(bounds.width, bounds.height)
        gradient.frame = bounds
        gradient.cornerRadius = side * 0.24
        gradient.colors = [UIColor.systemPurple.resolvedColor(with: traitCollection).cgColor,
                           ExampleTheme.accent.resolvedColor(with: traitCollection).cgColor]
        symbol.frame = bounds.insetBy(dx: side * 0.25, dy: side * 0.25)
    }
}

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

/// A single feature and its description, presented as one accessible element.
@MainActor
private final class FeatureCard: UIView {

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

/// Lists three illustrative sources of content for a project.
/// Its height comes from `sizeThatFits(_:)`, which WelcomeKit measures by default.
@MainActor
final class ContentSourcesView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The informational source rows in the order presented to the user.
    private let rows = [
        ContentSourceRow(title: "Files", subtitle: "iCloud Drive and your file providers",
                        symbol: "folder.fill", color: .systemBlue),
        ContentSourceRow(title: "Photos", subtitle: "Images that capture your ideas",
                        symbol: "photo.fill", color: .systemIndigo),
        ContentSourceRow(title: "Links", subtitle: "Inspiration from around the web",
                        symbol: "link", color: .systemGreen)
    ]

    // MARK: - View Creation

    /// Creates vertically stacked source rows that grow with their text content.
    override init(frame: CGRect) {
        super.init(frame: frame)

        rows.forEach(addSubview)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Widens the rows beside the text so most descriptions fit on one line, while leaving the
    /// title room to wrap onto just two.
    var minimumWidthBesideText: CGFloat { 312 }

    /// Measures each row independently so longer descriptions can wrap naturally.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let rowSize = CGSize(width: size.width, height: .greatestFiniteMagnitude)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(rowSize).height }
        return CGSize(width: size.width, height: height + CGFloat(rows.count - 1) * 12)
    }

    /// Places the rows at their measured heights with a consistent gap between cards.
    override func layoutSubviews() {
        super.layoutSubviews()

        let rowSize = CGSize(width: bounds.width, height: .greatestFiniteMagnitude)
        var y: CGFloat = 0

        // Stack each row at its measured height, 12 points below the one before it.
        for row in rows {
            let height = row.sizeThatFits(rowSize).height
            row.frame = CGRect(x: 0, y: y, width: bounds.width, height: height)
            y += height + 12
        }
    }
}

/// A descriptive content source with a colored symbol and Dynamic Type labels.
@MainActor
private final class ContentSourceRow: UIView {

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

/// Arranges three original project cards in a fan for the optional samples page.
@MainActor
final class SampleCardsView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The blue card positioned behind the left edge of the front card.
    private let left = SampleCardView(title: "ORBIT", subtitle: "Plan a launch",
                                      colors: [.systemCyan, .systemBlue], symbol: "moon.stars.fill")

    /// The green card positioned behind the right edge of the front card.
    private let right = SampleCardView(title: "WILDS", subtitle: "Find inspiration",
                                       colors: [.systemMint, .systemGreen], symbol: "leaf.fill")

    /// The orange card centered above the other two cards.
    private let frontCard = SampleCardView(title: "SPARK", subtitle: "Start something new",
                                            colors: [.systemOrange, .systemRed], symbol: "sparkles")

    // MARK: - Layout Constants

    /// The share of the media height the cards use, leaving room for the rear cards' tilt.
    private static let cardHeightShare: CGFloat = 0.9

    /// Each card's width as a share of its height: tall and narrow, so they read as cards.
    private static let cardAspectRatio: CGFloat = 0.56

    /// The fan's width as a multiple of a card's height, covering the rear cards' offset and tilt.
    private static let fanWidthRatio: CGFloat = 1.45

    // MARK: - View Creation

    /// Installs the cards in display order and describes them as one illustration.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Add the front card last, so it overlaps the two rear cards.
        [left, right, frontCard].forEach(addSubview)

        // Describe the fan to VoiceOver as a single image.
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = "Three starter project cards: Orbit, Wilds, and Spark"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Fits the three cards within the media region and angles the rear cards outward.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Preserve the card aspect ratio as the available media size changes. The cards are
        // tall and narrow, so they read as cards rather than tiles on wide layouts.
        let height = min(bounds.height * Self.cardHeightShare, bounds.width / Self.fanWidthRatio)
        let width = height * Self.cardAspectRatio

        // Size through bounds rather than frame, so the rear cards' rotation doesn't distort them.
        for card in [left, right, frontCard] {
            card.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        }

        // Spread the rear cards to either side and slightly lower, with the front card raised between them.
        left.center = CGPoint(x: bounds.midX - width * 0.62, y: bounds.midY + height * 0.06)
        right.center = CGPoint(x: bounds.midX + width * 0.62, y: bounds.midY + height * 0.06)
        frontCard.center = CGPoint(x: bounds.midX, y: bounds.midY - height * 0.06)

        // Tilt the rear cards outward by 12 degrees.
        left.transform = CGAffineTransform(rotationAngle: -.pi / 15)
        right.transform = CGAffineTransform(rotationAngle: .pi / 15)
    }

    /// Reserves a region proportional to the page width, capped on wide layouts.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        min(width * 0.72, 240)
    }

    /// The fan and its shadows occupy the center of the view. Its empty sides can sit beside
    /// Back when a tall page needs the space at the top of the safe area.
    var contentBounds: CGRect {
        let cards = left.frame.union(right.frame).union(frontCard.frame)
        let shadows = cards.offsetBy(dx: 0, dy: 10).insetBy(dx: -14, dy: -14)
        return cards.union(shadows)
    }

    /// Checks each tilted card separately, so Back can occupy the fan's empty upper corners.
    /// Include the shadows in the check to leave a little breathing room around the artwork.
    func contentIntersects(_ rect: CGRect) -> Bool {
        [left, right, frontCard].contains { card in
            card.contentIntersects(rect)
        }
    }

    /// Beside the text, the fan fits the column's height as well as its width.
    func preferredSize(fitting size: CGSize) -> CGSize {
        let height = min(preferredHeight(forWidth: size.width), size.height)
        let fanWidth = ceil(height * Self.cardHeightShare * Self.fanWidthRatio)
        return CGSize(width: min(fanWidth, size.width), height: height)
    }
}

/// A decorative project card composed of a gradient, symbol, and fixed artwork typography.
@MainActor
private final class SampleCardView: UIView {

    // MARK: - Private Properties

    /// The diagonal background gradient beneath the card artwork.
    private let gradient = CAGradientLayer()

    /// The project's display title at the bottom of the card.
    private let titleLabel = UILabel()

    /// The short uppercase tagline beneath the title.
    private let subtitleLabel = UILabel()

    /// The SF Symbol used as the card's central illustration.
    private let symbolView: UIImageView

    // MARK: - View Creation

    /// Creates a project card without requiring a bundled image asset.
    /// - Parameters:
    ///   - title: The project's title.
    ///   - subtitle: The tagline displayed beneath the title.
    ///   - colors: The colors used by the diagonal background gradient.
    ///   - symbol: The SF Symbol name used for the card illustration.
    init(title: String, subtitle: String, colors: [UIColor], symbol: String) {
        symbolView = UIImageView(image: UIImage(systemName: symbol))
        super.init(frame: .zero)

        // A border and drop shadow separate overlapping cards from one another.
        layer.cornerRadius = 9
        layer.borderColor = UIColor.white.withAlphaComponent(0.9).cgColor
        layer.borderWidth = 1.5
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowRadius = 14
        layer.shadowOpacity = 0.35
        layer.shadowOffset = CGSize(width: 0, height: 10)

        // Fill the card with a diagonal gradient, rounded to match its border.
        gradient.colors = colors.map(\.cgColor)
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.cornerRadius = 9
        layer.insertSublayer(gradient, at: 0)

        // Draw the illustration in slightly translucent white, scaled without distortion.
        symbolView.tintColor = UIColor.white.withAlphaComponent(0.86)
        symbolView.contentMode = .scaleAspectFit

        // These labels form part of the illustration; the parent supplies its accessible description.
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 23, weight: .black)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.5
        titleLabel.textColor = .white

        subtitleLabel.text = subtitle.uppercased()
        subtitleLabel.font = .systemFont(ofSize: 8, weight: .semibold)
        subtitleLabel.adjustsFontSizeToFitWidth = true
        subtitleLabel.minimumScaleFactor = 0.5
        subtitleLabel.textColor = .white

        // Add the artwork above the gradient layer.
        [symbolView, titleLabel, subtitleLabel].forEach(addSubview)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Updates the background, shadow, and artwork to match the card's current size.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Resize the gradient and give the shadow an explicit path, so it isn't derived from the content.
        gradient.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 9).cgPath

        // Center the symbol horizontally in the upper part, and pin the title and tagline near the bottom.
        symbolView.frame = CGRect(x: bounds.width * 0.18, y: bounds.height * 0.15,
                                  width: bounds.width * 0.64, height: bounds.height * 0.45)
        titleLabel.frame = CGRect(x: 12, y: bounds.height - 54, width: bounds.width - 24, height: 30)
        subtitleLabel.frame = CGRect(x: 12, y: bounds.height - 23, width: bounds.width - 24, height: 12)
    }

    /// Tests a rectangle in the fan's coordinates against this card and its shadow.
    /// Using the tilted outline preserves empty space that its rectangular frame would include.
    func contentIntersects(_ rect: CGRect) -> Bool {
        guard !rect.isEmpty, !bounds.isEmpty else { return false }

        // Expand in the card's own coordinates, where the shadow's offset and radius are defined.
        let shadow = bounds.offsetBy(dx: layer.shadowOffset.width, dy: layer.shadowOffset.height)
            .insetBy(dx: -layer.shadowRadius, dy: -layer.shadowRadius)
        let outline = bounds.union(shadow)
        let corners = [CGPoint(x: outline.minX, y: outline.minY),
                       CGPoint(x: outline.maxX, y: outline.minY),
                       CGPoint(x: outline.maxX, y: outline.maxY),
                       CGPoint(x: outline.minX, y: outline.maxY)].map { point in
            let rotated = CGPoint(x: point.x - bounds.midX, y: point.y - bounds.midY).applying(transform)
            return CGPoint(x: center.x + rotated.x, y: center.y + rotated.y)
        }
        let rectCorners = [CGPoint(x: rect.minX, y: rect.minY),
                           CGPoint(x: rect.maxX, y: rect.minY),
                           CGPoint(x: rect.maxX, y: rect.maxY),
                           CGPoint(x: rect.minX, y: rect.maxY)]

        // Two rectangles overlap only if their projections overlap along each edge's normal.
        // Work directly from the card's layout, without including the fan's entrance animation.
        let axes = [CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1),
                    CGPoint(x: -transform.b, y: transform.a),
                    CGPoint(x: -transform.d, y: transform.c)]
        return axes.allSatisfy { axis in
            let cardProjection = corners.map { $0.x * axis.x + $0.y * axis.y }
            let rectProjection = rectCorners.map { $0.x * axis.x + $0.y * axis.y }
            return cardProjection.max()! > rectProjection.min()! &&
                rectProjection.max()! > cardProjection.min()!
        }
    }
}

// MARK: - Example View Helpers

@MainActor
extension UILabel {

    /// Creates a multiline label that follows the user's preferred text size.
    /// - Parameters:
    ///   - text: The label's displayed text.
    ///   - style: The Dynamic Type text style used to select its font.
    ///   - color: The text color.
    static func example(_ text: String, style: UIFont.TextStyle, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}
