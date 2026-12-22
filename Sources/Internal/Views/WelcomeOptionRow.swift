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

    /// The shared colors and base fonts used by this row.
    private let appearance: WelcomeAppearance

    /// Reports a user-initiated selection change to the owning page.
    private let onChange: (Bool) -> Void

    // MARK: - Content Views

    /// The switch showing whether the option is on or off.
    private let selectionSwitch = UISwitch()

    /// The switch's title and optional supporting description.
    private let labels: WelcomeLabelPair

    /// Keeps both labels clear of the row's rounded leading edge.
    private static let labelLeadingInset: CGFloat = 24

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

    /// Creates a selectable row with the option's initial selection, calling `onChange` only after the
    /// user changes the row's selection.
    init(
        option: WelcomeOption,
        appearance: WelcomeAppearance,
        onChange: @escaping (Bool) -> Void
    ) {
        // Store the row's configuration before the control is created.
        self.appearance = appearance
        self.onChange = onChange
        labels = WelcomeLabelPair(title: option.title, detail: option.detail, appearance: appearance, spacing: 5)

        super.init(frame: .zero)

        // Fill the row with the secondary background so it stands out from the page.
        self.backgroundColor = appearance.secondaryBackgroundColor

        // Apply the initial selection, and round the row into a capsule.
        isSelected = option.initiallySelected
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

        // Give touches and accessibility focus to the row as a whole.
        for label in [labels.title, labels.detail] {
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
        fatalError("Use init(option:appearance:onChange:)")
    }

    // MARK: - Layout and Trait Changes

    /// Fits both descriptions at the proposed width while preserving a generous touch target.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = max(0, size.width)
        let height = labels.height(forWidth: labelWidth(forRowWidth: width))
        return CGSize(width: width, height: max(64, height + 32))
    }

    /// Places the switch at the trailing edge and centers the text beside it.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Center the text vertically, leaving room for the switch on its trailing side.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let width = labelWidth(forRowWidth: bounds.width)
        let column = CGRect(x: Self.labelLeadingInset, y: 0, width: width, height: bounds.height)
        labels.layout(in: column.mirrored(in: bounds, when: isRightToLeft))

        // Center the switch, at its fixed size, vertically at the row's trailing edge.
        let switchSize = selectionSwitch.intrinsicContentSize
        let switchFrame = CGRect(
            x: bounds.width - 16 - switchSize.width,
            y: (bounds.height - switchSize.height) / 2,
            width: switchSize.width,
            height: switchSize.height
        )

        selectionSwitch.frame = switchFrame.mirrored(in: bounds, when: isRightToLeft)
    }

    /// Leaves room for both margins, the switch, and a 14-point gap.
    private func labelWidth(forRowWidth width: CGFloat) -> CGFloat {
        max(0, width - Self.labelLeadingInset - 14 - selectionSwitch.intrinsicContentSize.width - 16)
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

    /// Toggles the answer and reports it to the owning page.
    @objc private func toggleSelection(_ sender: UIView) {
        isSelected.toggle()
        onChange(isSelected)

        // The switch has already moved itself when it was the one tapped, so only sync it otherwise.
        if sender != selectionSwitch {
            selectionSwitch.setOn(isSelected, animated: true)
        }
    }

    // MARK: - Appearance Updates

    /// Scales each label from the original base font for the current content size category.
    private func updateFonts() {
        labels.title.font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: appearance.bodyFont,
            compatibleWith: traitCollection
        )

        labels.detail.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(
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
