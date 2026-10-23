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

/// A full-width switch row that exposes its title, detail, and selection as one element.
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

    /// The switch showing whether the option is on or off.
    private let selectionSwitch = UISwitch()

    /// The option's primary label.
    private let titleLabel = UILabel()

    /// The optional supporting description below the title.
    private let detailLabel = UILabel()

    // MARK: - Control State

    /// Updates the accessibility state whenever selection changes.
    override var isSelected: Bool {
        didSet {
            updateSelectionAccessibility()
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
        // Store the row's configuration before the control is created.
        self.option = option
        self.appearance = appearance
        self.onChange = onChange

        super.init(frame: .zero)

        // Fill the row with the secondary background so it stands out from the page.
        self.backgroundColor = appearance.secondaryBackgroundColor

        // Apply the initial selection, and round the row into a capsule.
        self.isSelected = isSelected
        if #available(iOS 26.0, *) {
            self.cornerConfiguration = .capsule()
        } else {
            layer.cornerRadius = 16
            layer.cornerCurve = .continuous
        }

        // VoiceOver reads the title and detail together as the row's label. Its button trait
        // already supplies a localized hint, so the row doesn't add one of its own.
        isAccessibilityElement = true
        accessibilityLabel = [option.title, option.detail].compactMap { $0 }.joined(separator: ". ")

        // Show the option's title in the heading color.
        titleLabel.text = option.title
        titleLabel.textColor = appearance.titleColor

        // Show the optional detail in the body color, hiding it when there is none.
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

        // Add the switch, tinted like the rest of the flow and hidden from VoiceOver in favor of the row.
        selectionSwitch.isAccessibilityElement = false
        selectionSwitch.isOn = isSelected
        selectionSwitch.onTintColor = tintColor
        selectionSwitch.addTarget(self, action: #selector(toggleSelection(_:)), for: .valueChanged)
        addSubview(selectionSwitch)

        // Make the whole row tappable, then apply fonts and state once every view is configured.
        addTarget(self, action: #selector(toggleSelection(_:)), for: .touchUpInside)
        updateFonts()
        updateSelectionAccessibility()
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

    /// Places the switch at the trailing edge and centers the text beside it.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Size the switch first, since the text's position depends on its width.
        selectionSwitch.sizeToFit()
        let switchWidth = selectionSwitch.frame.width

        // Center the text vertically, leaving room for the switch on its trailing side.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let width = labelWidth(forRowWidth: bounds.width)
        let heights = labelHeights(forWidth: width)
        let textHeight = heights.title + heights.detail + (detailLabel.isHidden ? 0 : 5)
        let textY = (bounds.height - textHeight) / 2

        // Stack the detail below the title, with a small gap when the detail is visible.
        let titleFrame = CGRect(x: 16, y: textY, width: width, height: heights.title)
        let detailFrame = CGRect(
            x: 16,
            y: titleFrame.maxY + (detailLabel.isHidden ? 0 : 5),
            width: width,
            height: heights.detail
        )

        // Center the switch vertically at the row's trailing edge.
        selectionSwitch.sizeToFit()
        let switchFrame = CGRect(
            x: bounds.width - 16 - switchWidth,
            y: (bounds.height - selectionSwitch.frame.height) / 2,
            width: switchWidth,
            height: selectionSwitch.frame.height
        )

        // Apply each frame, mirrored for right-to-left.
        titleLabel.frame = titleFrame.mirrored(in: bounds, when: isRightToLeft)
        detailLabel.frame = detailFrame.mirrored(in: bounds, when: isRightToLeft)
        selectionSwitch.frame = switchFrame.mirrored(in: bounds, when: isRightToLeft)
    }

    /// Leaves room for two 16-point margins, the switch, and a 14-point gap.
    private func labelWidth(forRowWidth width: CGFloat) -> CGFloat {
        max(0, width - 16 - selectionSwitch.intrinsicContentSize.width - 14 - 16)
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

    /// Colors the switch with the inherited or explicit tint, as UISwitch otherwise uses system green.
    override func tintColorDidChange() {
        super.tintColorDidChange()
        selectionSwitch.onTintColor = tintColor
    }

    /// Refreshes Dynamic Type fonts for the current traits.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory else {
            return
        }

        // Rescale the fonts for the new text size, then remeasure the labels.
        updateFonts()
        setNeedsLayout()
    }

    // MARK: - Selection Handling

    /// Performs the same selection change for an accessibility activation as for a tap.
    override func accessibilityActivate() -> Bool {
        toggleSelection(_: self)
        return true
    }

    /// Toggles the answer and notifies both control targets and the owning page.
    @objc private func toggleSelection(_ sender: UIView) {
        // Flip the answer, and report it to the control's targets and the owning page.
        isSelected.toggle()
        sendActions(for: .valueChanged)
        onChange(isSelected)

        // The switch has already moved itself when it was the one tapped, so only sync it otherwise.
        if sender != selectionSwitch {
            selectionSwitch.setOn(isSelected, animated: true)
        }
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

    /// Update the accessibility state when toggled. VoiceOver announces the selected trait in the
    /// user's language, so the row supplies no value of its own that would repeat it untranslated.
    private func updateSelectionAccessibility() {
        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
    }
}
