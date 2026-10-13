//
//  WelcomeOptionRow.swift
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

/// A full-width checkbox control that exposes its title, detail, and selection as one element.
@MainActor
internal final class WelcomeOptionRow: UIControl {

    // MARK: - Configuration

    /// The option's identifier and display text.
    private let option: WelcomeOption

    /// The shared colors and base fonts used by this row.
    private let appearance: WelcomeAppearance

    /// Reports a user-initiated selection change to the owning page.
    private let onChange: (Bool) -> Void

    // MARK: - Content Views

    /// The checkbox symbol reflecting the row's current selection.
    private let checkmark = UIImageView()

    /// The option's primary label.
    private let titleLabel = UILabel()

    /// The optional supporting description below the title.
    private let detailLabel = UILabel()

    // MARK: - Control State

    /// Updates the checkbox, border, and accessibility state whenever selection changes.
    override var isSelected: Bool {
        didSet {
            updateSelectionAppearance()
        }
    }

    /// Dims the entire row while it is being pressed.
    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.7 : 1
        }
    }

    // MARK: - Initialization

    /// Creates a selectable row with the supplied answer state.
    /// - Parameters:
    ///   - option: The option's text and identifier.
    ///   - appearance: The shared welcome appearance.
    ///   - isSelected: The current answer for this option.
    ///   - onChange: Called after the user changes the row's selection.
    init(
        option: WelcomeOption,
        appearance: WelcomeAppearance,
        isSelected: Bool,
        onChange: @escaping (Bool) -> Void
    ) {
        self.option = option
        self.appearance = appearance
        self.onChange = onChange
        super.init(frame: .zero)

        // Style the row as a single touch target with one accessibility element.
        self.isSelected = isSelected
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        isAccessibilityElement = true
        accessibilityLabel = [option.title, option.detail].compactMap { $0 }.joined(separator: ". ")
        accessibilityHint = "Double-tap to change this option."

        titleLabel.text = option.title
        titleLabel.textColor = appearance.titleColor

        detailLabel.text = option.detail
        detailLabel.textColor = appearance.bodyColor
        detailLabel.isHidden = option.detail == nil

        // Let touches and accessibility focus belong to the control rather than its labels.
        for label in [titleLabel, detailLabel] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            label.isUserInteractionEnabled = false
            label.accessibilityElementsHidden = true
            addSubview(label)
        }

        // Align the checkbox beside labels that can wrap to any number of lines.
        checkmark.isUserInteractionEnabled = false
        checkmark.isAccessibilityElement = false
        checkmark.contentMode = .scaleAspectFit
        addSubview(checkmark)

        // Apply the initial state after all of the row's views have been configured.
        addTarget(self, action: #selector(toggleSelection), for: .touchUpInside)
        updateFonts()
        updateSelectionAppearance()
    }

    /// Option rows require their configuration and change callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(option:appearance:isSelected:onChange:)")
    }

    // MARK: - Layout and Trait Changes

    /// Fits both descriptions at the proposed width while preserving a generous touch target.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = max(0, size.width)
        let heights = labelHeights(forWidth: labelWidth(forRowWidth: width))
        let textHeight = heights.title + heights.detail + (detailLabel.isHidden ? 0 : 5)
        return CGSize(width: width, height: max(64, textHeight + 32))
    }

    /// Places the checkbox at the leading edge and centers the text beside it.
    override func layoutSubviews() {
        super.layoutSubviews()

        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let width = labelWidth(forRowWidth: bounds.width)
        let heights = labelHeights(forWidth: width)
        let textHeight = heights.title + heights.detail + (detailLabel.isHidden ? 0 : 5)
        let textX: CGFloat = isRightToLeft ? 16 : 16 + 26 + 14
        let textY = (bounds.height - textHeight) / 2

        titleLabel.frame = CGRect(x: textX, y: textY, width: width, height: heights.title)
        detailLabel.frame = CGRect(
            x: textX,
            y: titleLabel.frame.maxY + (detailLabel.isHidden ? 0 : 5),
            width: width,
            height: heights.detail
        )

        checkmark.frame = CGRect(
            x: isRightToLeft ? bounds.width - 16 - 26 : 16,
            y: (bounds.height - 26) / 2,
            width: 26,
            height: 26
        )
    }

    /// Leaves room for two 16-point margins, a 26-point checkbox, and a 14-point gap.
    private func labelWidth(forRowWidth width: CGFloat) -> CGFloat {
        max(0, width - 16 - 26 - 14 - 16)
    }

    /// Measures wrapped text consistently for both the row's height and its label frames.
    private func labelHeights(forWidth width: CGFloat) -> (title: CGFloat, detail: CGFloat) {
        guard width > 0 else {
            return (0, 0)
        }

        let fittingSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        let titleHeight = ceil(titleLabel.sizeThatFits(fittingSize).height)
        let detailHeight = detailLabel.isHidden ? 0 : ceil(detailLabel.sizeThatFits(fittingSize).height)
        return (titleHeight, detailHeight)
    }

    /// Refreshes Dynamic Type fonts and resolves the selection border for the current traits.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            updateFonts()
            setNeedsLayout()
        }

        updateSelectionAppearance()
    }

    /// Refreshes derived colors when the host changes its tint or this row joins a new hierarchy.
    override func tintColorDidChange() {
        super.tintColorDidChange()

        updateSelectionAppearance()
    }

    // MARK: - Selection Handling

    /// Performs the same selection change for an accessibility activation as for a tap.
    override func accessibilityActivate() -> Bool {
        toggleSelection()
        return true
    }

    /// Toggles the answer and notifies both control targets and the owning page.
    @objc private func toggleSelection() {
        isSelected.toggle()
        sendActions(for: .valueChanged)
        onChange(isSelected)
    }

    // MARK: - Appearance Updates

    /// Scales each label from the original base font for the current content size category.
    private func updateFonts() {
        titleLabel.font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: appearance.bodyFont,
            compatibleWith: traitCollection
        )

        detailLabel.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(
            for: appearance.captionFont,
            compatibleWith: traitCollection
        )
    }

    /// Keeps the visual checkbox and the spoken selection state in sync.
    private func updateSelectionAppearance() {
        let accentColor: UIColor = tintColor
        checkmark.image = UIImage(
            systemName: isSelected ? "checkmark.square.fill" : "square",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 25, weight: .medium)
        )
        // Selected symbols inherit directly, including UIKit's tint adjustment for dimmed views.
        checkmark.tintColor = isSelected ? nil : appearance.captionColor

        backgroundColor = accentColor.withAlphaComponent(isSelected ? 0.12 : 0.045)
        layer.borderColor = (
            isSelected ? accentColor.withAlphaComponent(0.65) : appearance.captionColor.withAlphaComponent(0.25)
        ).resolvedColor(with: traitCollection).cgColor

        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        accessibilityValue = isSelected ? "Selected" : "Not selected"
    }
}
