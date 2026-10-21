//
//  WelcomeTitleView.swift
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

/// Displays a page heading with one label per line break, so each line can animate on its own.
/// VoiceOver reads the lines together as a single heading.
@MainActor
internal final class WelcomeTitleView: UIView {

    // MARK: - Lines

    /// One label for each line of the heading, in reading order.
    private(set) var lineLabels: [UILabel] = []

    // MARK: - Creation

    /// Creates an empty heading. Call `setText(_:)` to add its lines.
    init() {
        super.init(frame: .zero)

        // Report the heading as one static-text header rather than as separate lines.
        isAccessibilityElement = true
        accessibilityTraits = [.staticText, .header]
    }

    /// The title view is only created in code.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init()")
    }

    // MARK: - Configuration

    /// Displays text whose fonts are already scaled, splitting it into one label per line break.
    /// - Parameters:
    ///   - text: The complete heading, using `\n` to separate lines.
    ///   - font: The fallback font for text without its own font attributes.
    ///   - color: The fallback color for text without its own color attributes.
    func setText(_ text: NSAttributedString, font: UIFont, color: UIColor) {
        // Split the heading into one attributed string per line.
        let lines = Self.lines(in: text)

        // The heading's line count only changes with its text, so reuse labels where possible.
        while lineLabels.count > lines.count {
            lineLabels.removeLast().removeFromSuperview()
        }
        while lineLabels.count < lines.count {
            let label = UILabel()
            label.numberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.adjustsFontForContentSizeCategory = true
            addSubview(label)
            lineLabels.append(label)
        }

        // Fallback attributes must be set before the text so they fill in unstyled ranges.
        for (label, line) in zip(lineLabels, lines) {
            label.font = font
            label.textColor = color
            label.attributedText = line
        }

        // VoiceOver reads every line as one heading, and the new text needs measuring again.
        accessibilityLabel = lines.map(\.string).joined(separator: " ")
        setNeedsLayout()
    }

    /// Splits text at each line break, keeping every line's attributes.
    /// - Parameter text: The text to split.
    /// - Returns: Each line without its line break. Text without breaks is returned as one line.
    private static func lines(in text: NSAttributedString) -> [NSAttributedString] {
        let string = text.string as NSString
        var lines: [NSAttributedString] = []
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length),
                                   options: [.byLines, .substringNotRequired]) { _, range, _, _ in
            lines.append(text.attributedSubstring(from: range))
        }
        return lines.isEmpty ? [text] : lines
    }

    // MARK: - Layout

    /// Measures the lines stacked without spacing, matching a single multiline label.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let height = lineLabels.reduce(0) { total, label in
            total + lineHeight(of: label, width: size.width)
        }
        return CGSize(width: size.width, height: height)
    }

    /// Stacks the lines from the top, each wrapping within the full width.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Place each line directly below the one before it, at its own wrapped height.
        var y: CGFloat = 0
        for label in lineLabels {
            let height = lineHeight(of: label, width: bounds.width)
            label.setLayoutFrame(CGRect(x: 0, y: y, width: bounds.width, height: height))
            y += height
        }
    }

    /// Measures one line, which may itself wrap at large text sizes or narrow widths.
    /// - Parameters:
    ///   - label: The line's label.
    ///   - width: The width available to the line.
    /// - Returns: The line's height, rounded up to whole points.
    private func lineHeight(of label: UILabel, width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        return ceil(label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }
}

extension UIView {

    /// Positions the view using its bounds and center, which stay valid while the
    /// entrance animation offsets it with a transform. Assigning `frame` to a
    /// transformed view gives undefined results.
    /// - Parameter frame: The view's untransformed frame in its superview.
    func setLayoutFrame(_ frame: CGRect) {
        bounds.size = frame.size
        center = CGPoint(x: frame.midX, y: frame.midY)
    }
}

