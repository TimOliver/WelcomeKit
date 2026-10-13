//
//  WelcomeMediaViews.swift
//  iComicsExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// Centers the example's illustrated app icon in the welcome page's media region.
@MainActor
final class AppIconMediaView: UIView {

    // MARK: - Private Properties

    /// The original placeholder icon, drawn entirely within the example target.
    private let icon = ComicIconView()

    // MARK: - View Creation

    /// Creates the icon container and its surrounding orange glow.
    override init(frame: CGRect) {
        super.init(frame: frame)

        addSubview(icon)
        icon.layer.shadowColor = IComicsTheme.orange.cgColor
        icon.layer.shadowOpacity = 0.2
        icon.layer.shadowRadius = 32
        icon.layer.shadowOffset = .zero

        // Expose the illustration as one image, without its decorative subviews.
        isAccessibilityElement = true
        accessibilityLabel = "iComics app icon"
        accessibilityTraits = .image
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Sizes the icon to fit the media region while leaving room for its shadow.
    override func layoutSubviews() {
        super.layoutSubviews()

        let side = min(158, bounds.width * 0.52, bounds.height * 0.78)
        icon.frame = CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2,
                            width: side, height: side)
        icon.layer.shadowPath = UIBezierPath(roundedRect: icon.bounds, cornerRadius: side * 0.24).cgPath
    }
}

/// Original, code-drawn placeholder artwork, kept inside the example target.
@MainActor
private final class ComicIconView: UIView {

    // MARK: - View Creation

    /// Creates a transparent drawing surface that redraws when its size changes.
    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Drawing

    /// Draws the rounded orange tile, halftone texture, and comic speech bubble.
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }

        let side = min(bounds.width, bounds.height)

        // Clip the gradient and halftone texture to the icon's rounded outline.
        context.saveGState()
        UIBezierPath(roundedRect: bounds, cornerRadius: side * 0.24).addClip()
        let colors = [UIColor(red: 1, green: 0.72, blue: 0.25, alpha: 1).cgColor,
                      UIColor(red: 0.95, green: 0.44, blue: 0.06, alpha: 1).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: colors as CFArray, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: side), options: [])
        }

        UIColor.black.withAlphaComponent(0.12).setFill()
        for row in 0..<9 {
            for column in 0..<20 {
                let point = CGPoint(x: CGFloat(column) * side / 18, y: side * 0.63 + CGFloat(row) * side / 21)
                UIBezierPath(ovalIn: CGRect(x: point.x, y: point.y, width: side * 0.014, height: side * 0.014)).fill()
            }
        }
        context.restoreGState()

        // Draw the speech bubble above the textured background.
        let bubble = UIBezierPath()
        bubble.move(to: CGPoint(x: side * 0.25, y: side * 0.23))
        bubble.addLine(to: CGPoint(x: side * 0.75, y: side * 0.23))
        bubble.addQuadCurve(to: CGPoint(x: side * 0.81, y: side * 0.29),
                            controlPoint: CGPoint(x: side * 0.81, y: side * 0.23))
        bubble.addLine(to: CGPoint(x: side * 0.81, y: side * 0.65))
        bubble.addQuadCurve(to: CGPoint(x: side * 0.75, y: side * 0.71),
                            controlPoint: CGPoint(x: side * 0.81, y: side * 0.71))
        bubble.addLine(to: CGPoint(x: side * 0.48, y: side * 0.71))
        bubble.addLine(to: CGPoint(x: side * 0.36, y: side * 0.84))
        bubble.addLine(to: CGPoint(x: side * 0.39, y: side * 0.71))
        bubble.addLine(to: CGPoint(x: side * 0.25, y: side * 0.71))
        bubble.addQuadCurve(to: CGPoint(x: side * 0.19, y: side * 0.65),
                            controlPoint: CGPoint(x: side * 0.19, y: side * 0.71))
        bubble.addLine(to: CGPoint(x: side * 0.19, y: side * 0.29))
        bubble.addQuadCurve(to: CGPoint(x: side * 0.25, y: side * 0.23),
                            controlPoint: CGPoint(x: side * 0.19, y: side * 0.23))
        bubble.close()
        UIColor.white.setFill()
        bubble.fill()
        UIColor(white: 0.09, alpha: 1).setStroke()
        bubble.lineWidth = side * 0.02
        bubble.lineJoinStyle = .round
        bubble.stroke()

        // Add the lowercase “i” inside the bubble.
        UIColor(white: 0.09, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: side * 0.46, y: side * 0.32, width: side * 0.08, height: side * 0.08)).fill()
        UIBezierPath(roundedRect: CGRect(x: side * 0.463, y: side * 0.44,
                                        width: side * 0.074, height: side * 0.21),
                     cornerRadius: side * 0.012).fill()
    }
}

/// Displays a two-by-two grid of comic file formats described by the welcome flow.
@MainActor
final class FormatGridView: UIView {

    // MARK: - View Creation

    /// Creates format cards whose labels determine their height through Auto Layout.
    override init(frame: CGRect) {
        super.init(frame: frame)

        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 12

        // Keep both cards in each row the same width as the available media width changes.
        for formats in [[("CBZ", "ZIP archive"), ("CBR", "RAR archive")],
                        [("PDF", "Document"), ("ZIP", "Image archive")]] {
            let row = UIStackView()
            row.spacing = 12
            row.distribution = .fillEqually

            for (title, subtitle) in formats {
                row.addArrangedSubview(FormatCard(title: title, subtitle: subtitle))
            }

            rows.addArrangedSubview(row)
        }

        install(rows, insets: NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// A single file format and its description, presented as one accessible element.
@MainActor
private final class FormatCard: UIView {

    // MARK: - View Creation

    /// Creates a card for one format using labels that scale with Dynamic Type.
    /// - Parameters:
    ///   - title: The file format abbreviation shown prominently on the card.
    ///   - subtitle: The short description beneath the abbreviation.
    init(title: String, subtitle: String) {
        super.init(frame: .zero)

        backgroundColor = IComicsTheme.card
        layer.cornerRadius = 16
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 0.18, alpha: 1).cgColor

        // Give the decorative file symbol a fixed size above the labels.
        let symbol = UIImageView(image: UIImage(systemName: "doc.text"))
        symbol.tintColor = UIColor(white: 0.37, alpha: 1)
        symbol.contentMode = .scaleAspectFit
        symbol.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            symbol.heightAnchor.constraint(equalToConstant: 30),
            symbol.widthAnchor.constraint(equalToConstant: 26)
        ])

        let titleLabel = UILabel.example(title, style: .headline, color: .white)
        let subtitleLabel = UILabel.example(subtitle, style: .caption1, color: IComicsTheme.secondary)
        let stack = UIStackView(arrangedSubviews: [symbol, titleLabel, subtitleLabel])
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 3
        stack.setCustomSpacing(12, after: symbol)
        install(stack, insets: NSDirectionalEdgeInsets(top: 16, leading: 14, bottom: 16, trailing: 14))

        // Read the format and description together instead of focusing each label.
        isAccessibilityElement = true
        accessibilityLabel = "\(title), \(subtitle)"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Lists the example app's three ways to import a comic collection.
@MainActor
final class ImportMethodsView: UIView {

    // MARK: - View Creation

    /// Creates vertically stacked import rows that grow with their text content.
    override init(frame: CGRect) {
        super.init(frame: frame)

        let stack = UIStackView(arrangedSubviews: [
            ImportMethodRow(title: "Files", subtitle: "iCloud Drive and your file providers",
                            symbol: "folder.fill", color: .systemBlue),
            ImportMethodRow(title: "USB", subtitle: "Copy comics from your computer",
                            symbol: "cable.connector", color: .systemIndigo),
            ImportMethodRow(title: "Wi-Fi Transfer", subtitle: "Add files from a browser",
                            symbol: "wifi", color: .systemGreen)
        ])
        stack.axis = .vertical
        stack.spacing = 12
        install(stack)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// A descriptive import method with a colored symbol and Dynamic Type labels.
@MainActor
private final class ImportMethodRow: UIView {

    // MARK: - View Creation

    /// Creates one informational row; the example does not perform an import when tapped.
    /// - Parameters:
    ///   - title: The name of the import method.
    ///   - subtitle: A short explanation of where files come from.
    ///   - symbol: The SF Symbol name used to illustrate the method.
    ///   - color: The background color of the symbol's tile.
    init(title: String, subtitle: String, symbol: String, color: UIColor) {
        super.init(frame: .zero)

        backgroundColor = IComicsTheme.card
        layer.cornerRadius = 17

        // Keep the symbol tile fixed while allowing the descriptive text to wrap.
        let icon = UIImageView(image: UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        ))
        icon.tintColor = .white
        icon.contentMode = .center
        icon.backgroundColor = color
        icon.layer.cornerRadius = 12
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 44),
            icon.heightAnchor.constraint(equalToConstant: 44)
        ])

        let labels = UIStackView(arrangedSubviews: [
            UILabel.example(title, style: .headline, color: .white),
            UILabel.example(subtitle, style: .subheadline, color: IComicsTheme.secondary)
        ])
        labels.axis = .vertical
        labels.spacing = 3

        let row = UIStackView(arrangedSubviews: [icon, labels])
        row.alignment = .center
        row.spacing = 14
        install(row, insets: NSDirectionalEdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))

        // Combine the method and its explanation into a single VoiceOver stop.
        isAccessibilityElement = true
        accessibilityLabel = "\(title). \(subtitle)"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Arranges three original placeholder covers in a fan for the optional samples page.
@MainActor
final class SampleCoversView: UIView {

    // MARK: - Private Properties

    /// The blue cover positioned behind the left edge of the front cover.
    private let left = SampleCoverView(title: "ORBIT", subtitle: "A new world",
                                      colors: [.systemCyan, .systemBlue], symbol: "moon.stars.fill")

    /// The green cover positioned behind the right edge of the front cover.
    private let right = SampleCoverView(title: "WILDS", subtitle: "Into the green",
                                       colors: [.systemMint, .systemGreen], symbol: "leaf.fill")

    /// The orange cover centered above the other two covers.
    private let frontCover = SampleCoverView(title: "SPARK", subtitle: "Every story starts here",
                                            colors: [.systemOrange, .systemRed], symbol: "sparkles")

    // MARK: - View Creation

    /// Installs the covers in display order and describes them as one illustration.
    override init(frame: CGRect) {
        super.init(frame: frame)

        [left, right, frontCover].forEach(addSubview)
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = "Three original demo comic covers: Orbit, Wilds, and Spark"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Fits the three covers within the media region and angles the rear covers outward.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Preserve the cover aspect ratio as the available media size changes.
        let height = min(bounds.height * 0.82, bounds.width * 0.60)
        let width = height * 0.66

        for cover in [left, right, frontCover] {
            cover.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        }

        left.center = CGPoint(x: bounds.midX - width * 0.62, y: bounds.midY + height * 0.06)
        right.center = CGPoint(x: bounds.midX + width * 0.62, y: bounds.midY + height * 0.06)
        frontCover.center = CGPoint(x: bounds.midX, y: bounds.midY - height * 0.06)
        left.transform = CGAffineTransform(rotationAngle: -.pi / 15)
        right.transform = CGAffineTransform(rotationAngle: .pi / 15)
    }
}

/// A decorative comic cover composed of a gradient, symbol, and fixed artwork typography.
@MainActor
private final class SampleCoverView: UIView {

    // MARK: - Private Properties

    /// The diagonal background gradient beneath the cover artwork.
    private let gradient = CAGradientLayer()

    /// The comic's display title at the bottom of the cover.
    private let titleLabel = UILabel()

    /// The short uppercase tagline beneath the title.
    private let subtitleLabel = UILabel()

    /// The SF Symbol used as the cover's central illustration.
    private let symbolView: UIImageView

    // MARK: - View Creation

    /// Creates a placeholder cover without requiring a bundled image asset.
    /// - Parameters:
    ///   - title: The comic's title.
    ///   - subtitle: The tagline displayed beneath the title.
    ///   - colors: The colors used by the diagonal background gradient.
    ///   - symbol: The SF Symbol name used for the cover illustration.
    init(title: String, subtitle: String, colors: [UIColor], symbol: String) {
        symbolView = UIImageView(image: UIImage(systemName: symbol))
        super.init(frame: .zero)

        // A border and drop shadow separate overlapping covers from one another.
        layer.cornerRadius = 9
        layer.borderColor = UIColor.white.withAlphaComponent(0.9).cgColor
        layer.borderWidth = 1.5
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowRadius = 14
        layer.shadowOpacity = 0.35
        layer.shadowOffset = CGSize(width: 0, height: 10)

        gradient.colors = colors.map(\.cgColor)
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.cornerRadius = 9
        layer.insertSublayer(gradient, at: 0)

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

        [symbolView, titleLabel, subtitleLabel].forEach(addSubview)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Updates the background, shadow, and artwork to match the cover's current size.
    override func layoutSubviews() {
        super.layoutSubviews()

        gradient.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 9).cgPath

        symbolView.frame = CGRect(x: bounds.width * 0.18, y: bounds.height * 0.15,
                                  width: bounds.width * 0.64, height: bounds.height * 0.45)
        titleLabel.frame = CGRect(x: 12, y: bounds.height - 54, width: bounds.width - 24, height: 30)
        subtitleLabel.frame = CGRect(x: 12, y: bounds.height - 23, width: bounds.width - 24, height: 12)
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

@MainActor
extension UIView {

    /// Adds a child view and pins its edges using directional insets.
    /// - Parameters:
    ///   - content: The child view to install.
    ///   - insets: The spacing between the child and this view's edges.
    func install(_ content: UIView, insets: NSDirectionalEdgeInsets = .zero) {
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.leading),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.trailing),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom)
        ])
    }
}
