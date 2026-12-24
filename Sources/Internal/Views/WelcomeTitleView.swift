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
    /// The font and color are fallbacks, used only for ranges without their own attributes.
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

    /// Splits text at each line break, keeping every line's attributes but dropping the breaks.
    /// Text without breaks is returned as one line.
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

    /// Report the widest line without shrinking the width used to wrap the heading.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        var result = CGSize.zero
        for label in lineLabels {
            let line = lineSize(of: label, width: size.width)
            result.width = max(result.width, line.width)
            result.height += line.height
        }
        return result
    }

    /// Stacks the lines from the top, each wrapping within the full width.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Place each line directly below the one before it, at its own wrapped height.
        var y: CGFloat = 0
        for label in lineLabels {
            let height = lineSize(of: label, width: bounds.width).height
            label.setLayoutFrame(CGRect(x: 0, y: y, width: bounds.width, height: height))
            y += height
        }
    }

    /// Measures one line, which may itself wrap at large text sizes or narrow widths, rounding its
    /// height up to whole points.
    private func lineSize(of label: UILabel, width: CGFloat) -> CGSize {
        guard width > 0 else { return .zero }
        let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: size.width, height: ceil(size.height))
    }
}
