//
//  WelcomePageContentView.swift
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

import CoreImage
import UIKit

/// Displays a single page's media, text, and selectable options.
/// The controller owns the answers and decides when the page becomes active.
@MainActor
internal final class WelcomePageContentView: UIView {

    // MARK: - Page Configuration

    /// The content and template displayed by this view.
    private let page: WelcomePage

    /// The colors, fonts, and maximum width supplied by the host.
    private let appearance: WelcomeAppearance

    // MARK: - Content Views

    /// Allows tall content to scroll without moving the controller's navigation controls.
    private let scrollView = WelcomePageScrollView()

    /// Fills at least the viewport height so shorter content can be vertically centered.
    private let contentContainer = UIView()

    /// Arranges the media, text, and option rows in their display order.
    private let composition = UIStackView()

    /// Groups the heading, body, and caption with their own spacing.
    private let textStack = UIStackView()

    /// The page heading, also used as the destination for accessibility focus.
    private let titleLabel = UILabel()

    /// The optional main description below the heading.
    private let bodyLabel = UILabel()

    /// The optional secondary description below the body.
    private let captionLabel = UILabel()

    /// Option controls indexed by identifier so the controller can restore their selections.
    private var optionRows: [String: WelcomeOptionRow] = [:]

    /// The custom media view created for this page, if one was supplied.
    private var mediaView: UIView?

    // MARK: - Layout and Presentation State

    /// Constrains the media container without imposing a height on the media view itself.
    private var mediaHeightConstraint: NSLayoutConstraint?

    /// The width used for the last media measurement; a negative value requests a new measurement.
    private var lastMediaWidth: CGFloat = -1

    /// Whether the controller has activated this page's media lifecycle.
    private var isActive = false

    /// The current welcome entrance animation, retained so it can be interrupted.
    private var entranceAnimator: UIViewPropertyAnimator?

    /// A temporary blurred snapshot that fades away during the welcome entrance.
    private var entranceOverlay: UIImageView?

    /// The element the controller should focus after settling on this page.
    var headingAccessibilityElement: Any? {
        titleLabel
    }

    // MARK: - Initialization

    /// Creates the page's view hierarchy and restores its current option selections.
    /// - Parameters:
    ///   - page: The page configuration to display.
    ///   - appearance: The shared appearance for this welcome flow.
    ///   - selections: The controller's current answers, indexed by option identifier.
    ///   - onSelectionChanged: Reports an option identifier and its new selection to the controller.
    init(
        page: WelcomePage,
        appearance: WelcomeAppearance,
        selections: [String: Bool],
        onSelectionChanged: @escaping (String, Bool) -> Void
    ) {
        self.page = page
        self.appearance = appearance
        super.init(frame: .zero)

        // Build the shared text and scrolling layout before adding template-specific content.
        backgroundColor = appearance.backgroundColor
        configureLayout()
        configureText()

        // Create a fresh media view for this page presentation.
        if let media = page.content.media {
            let view = media.makeView()
            view.translatesAutoresizingMaskIntoConstraints = false
            mediaView = view

            // Keep the imposed height off the media view itself so the host can
            // measure that view using systemLayoutSizeFitting at the supplied width.
            let container = UIView()
            container.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                view.topAnchor.constraint(equalTo: container.topAnchor),
                view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])

            composition.insertArrangedSubview(container, at: 0)
            let height = container.heightAnchor.constraint(equalToConstant: 240)
            height.isActive = true
            mediaHeightConstraint = height
            composition.setCustomSpacing(36, after: container)
        }

        // The rows display answers owned by the controller and report changes back to it.
        if !page.options.isEmpty {
            let choices = UIStackView()
            choices.axis = .vertical
            choices.spacing = 12

            for option in page.options {
                let row = WelcomeOptionRow(
                    option: option,
                    appearance: appearance,
                    isSelected: selections[option.id] ?? option.initiallySelected
                ) { isSelected in
                    onSelectionChanged(option.id, isSelected)
                }
                row.accessibilityIdentifier = "welcome.option.\(page.id).\(option.id)"
                optionRows[option.id] = row
                choices.addArrangedSubview(row)
            }

            composition.addArrangedSubview(choices)
        }
    }

    /// Page views require their content and selection callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:selections:onSelectionChanged:)")
    }

    // MARK: - Layout and Trait Changes

    /// Remeasures the media when its available width changes.
    override func layoutSubviews() {
        super.layoutSubviews()

        guard let media = page.content.media, let mediaView else {
            return
        }

        // Ignore unlaid-out widths and minor changes that would repeat the same measurement.
        let width = composition.bounds.width
        guard width > 0, abs(width - lastMediaWidth) > 0.5 else {
            return
        }

        lastMediaWidth = width
        let preferredHeight = media.preferredHeight(mediaView, width)

        // A bad host sizing result must not introduce an invalid Auto Layout constant.
        mediaHeightConstraint?.constant = preferredHeight.isFinite ? max(0, preferredHeight) : 240
    }

    /// Refreshes text and media sizing when the user's preferred text size changes.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configureText()
            lastMediaWidth = -1
            setNeedsLayout()
        }
    }

    // MARK: - Page State and Lifecycle

    /// Applies the controller's answers without reporting them as user interactions.
    /// - Parameter selections: The current answers indexed by option identifier.
    func updateSelections(_ selections: [String: Bool]) {
        for option in page.options {
            optionRows[option.id]?.isSelected = selections[option.id] ?? option.initiallySelected
        }
    }

    /// Activates the media once the controller has settled on this visible page.
    /// - Parameter animateWelcome: Whether the flow permits this page's welcome entrance animation.
    func activate(animateWelcome: Bool) {
        guard !isActive else {
            return
        }

        isActive = true

        if let mediaView {
            page.content.media?.didBecomeActive(mediaView)
        }

        if animateWelcome && page.isWelcome {
            animateEntrance()
        }
    }

    /// Ends the entrance effect and tells active media that this page is no longer active.
    func deactivate() {
        endEntranceAnimation()

        guard isActive else {
            return
        }

        isActive = false

        if let mediaView {
            page.content.media?.didResignActive(mediaView)
        }
    }

    // MARK: - View Configuration

    /// Creates a vertically centered composition that can grow into scrollable content.
    private func configureLayout() {
        // Keep the page's vertical scrolling independent of the outer horizontal pager.
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = false
        scrollView.isDirectionalLockEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.accessibilityIdentifier = "welcome.content.\(page.id)"
        addSubview(scrollView)

        // Separate the scrollable area from the content's preferred width and height.
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentContainer)

        composition.translatesAutoresizingMaskIntoConstraints = false
        composition.axis = .vertical
        composition.spacing = 24
        contentContainer.addSubview(composition)

        // Text uses tighter spacing than the surrounding media and options.
        textStack.axis = .vertical
        textStack.spacing = 16
        composition.addArrangedSubview(textStack)
        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(bodyLabel)
        textStack.addArrangedSubview(captionLabel)

        // Center a natural-height composition on tall displays. Its required top and
        // bottom padding grows the scrollable content on short displays and large text.
        let preferredWidth = composition.widthAnchor.constraint(
            equalTo: contentContainer.widthAnchor,
            constant: -48
        )
        preferredWidth.priority = .defaultHigh

        let preferredHeight = contentContainer.heightAnchor.constraint(
            equalTo: scrollView.frameLayoutGuide.heightAnchor
        )
        preferredHeight.priority = .defaultLow

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            contentContainer.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentContainer.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentContainer.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentContainer.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor),
            preferredHeight,

            composition.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            composition.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor),
            composition.topAnchor.constraint(greaterThanOrEqualTo: contentContainer.topAnchor, constant: 24),
            composition.bottomAnchor.constraint(lessThanOrEqualTo: contentContainer.bottomAnchor, constant: -24),
            composition.widthAnchor.constraint(lessThanOrEqualTo: contentContainer.widthAnchor, constant: -48),
            composition.widthAnchor.constraint(lessThanOrEqualToConstant: max(1, appearance.maximumContentWidth)),
            preferredWidth
        ])
    }

    /// Applies the configured text using fonts scaled from the original appearance values.
    private func configureText() {
        // Allow every label to grow vertically at larger accessibility text sizes.
        for label in [titleLabel, bodyLabel, captionLabel] {
            label.numberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.adjustsFontForContentSizeCategory = true
            label.setContentCompressionResistancePriority(.required, for: .vertical)
            label.setContentHuggingPriority(UILayoutPriority(751), for: .vertical)
        }

        // The heading always uses the large-title scale and is exposed as an accessibility header.
        titleLabel.text = page.content.title
        titleLabel.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
            for: appearance.titleFont,
            compatibleWith: traitCollection
        )
        titleLabel.textColor = appearance.titleColor
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.accessibilityIdentifier = "welcome.title.\(page.id)"

        // Optional descriptions disappear from the stack when no text was supplied.
        configure(
            bodyLabel,
            text: page.content.body,
            font: appearance.bodyFont,
            color: appearance.bodyColor,
            style: .body
        )

        configure(
            captionLabel,
            text: page.content.caption,
            font: appearance.captionFont,
            color: appearance.captionColor,
            style: .footnote
        )
    }

    /// Configures a plain or attributed description while preserving the host's text attributes.
    /// - Parameters:
    ///   - label: The label receiving the text.
    ///   - text: The original content, or `nil` to hide the label.
    ///   - font: The base font used for plain text and attributed ranges without a font.
    ///   - color: The label's fallback text color.
    ///   - style: The Dynamic Type scaling curve to apply.
    private func configure(
        _ label: UILabel,
        text: WelcomeText?,
        font: UIFont,
        color: UIColor,
        style: UIFont.TextStyle
    ) {
        label.isHidden = text == nil
        label.textColor = color

        let metrics = UIFontMetrics(forTextStyle: style)
        label.font = metrics.scaledFont(for: font, compatibleWith: traitCollection)

        switch text {
        case .plain(let string):
            label.attributedText = nil
            label.text = string

        case .attributed(let attributed):
            // Preserve emphasis and paragraph attributes, scaling each supplied font
            // from the original configuration rather than repeatedly scaling a label.
            let result = NSMutableAttributedString(attributedString: attributed)
            attributed.enumerateAttribute(
                .font,
                in: NSRange(location: 0, length: attributed.length)
            ) { value, range, _ in
                result.addAttribute(
                    .font,
                    value: metrics.scaledFont(for: value as? UIFont ?? font, compatibleWith: traitCollection),
                    range: range
                )
            }

            label.attributedText = result

        case nil:
            label.text = nil
        }
    }

    // MARK: - Welcome Entrance Animation

    /// Crossfades a blurred snapshot into the stationary content unless Reduce Motion is enabled.
    private func animateEntrance() {
        endEntranceAnimation()

        guard !UIAccessibility.isReduceMotionEnabled else {
            return
        }

        // Finish layout before rendering the snapshot and positioning its overlay.
        layoutIfNeeded()
        contentContainer.layoutIfNeeded()

        // The blur is a temporary, noninteractive snapshot. It uses public Core Image
        // APIs and never applies private layer filters to the host's custom view.
        if let image = blurredSnapshot() {
            let overlay = UIImageView(image: image)
            overlay.translatesAutoresizingMaskIntoConstraints = false
            overlay.isUserInteractionEnabled = false
            overlay.isAccessibilityElement = false
            overlay.accessibilityElementsHidden = true
            overlay.alpha = 0.72
            contentContainer.addSubview(overlay)

            NSLayoutConstraint.activate([
                overlay.leadingAnchor.constraint(equalTo: composition.leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: composition.trailingAnchor),
                overlay.topAnchor.constraint(equalTo: composition.topAnchor),
                overlay.bottomAnchor.constraint(equalTo: composition.bottomAnchor)
            ])

            entranceOverlay = overlay
        }

        // Keep the content in place while fading between its blurred and sharp appearances.
        composition.alpha = 0.08
        let animator = UIViewPropertyAnimator(duration: 1.2, curve: .easeOut) { [weak self] in
            self?.composition.alpha = 1
            self?.entranceOverlay?.alpha = 0
        }

        animator.addCompletion { [weak self] _ in
            self?.entranceOverlay?.removeFromSuperview()
            self?.entranceOverlay = nil
            self?.entranceAnimator = nil
        }

        entranceAnimator = animator
        animator.startAnimation()
    }

    /// Removes any transient entrance state and restores the content's full opacity.
    private func endEntranceAnimation() {
        entranceAnimator?.stopAnimation(true)
        entranceAnimator = nil
        entranceOverlay?.removeFromSuperview()
        entranceOverlay = nil
        composition.alpha = 1
    }

    /// Renders and blurs the composition for the temporary entrance overlay.
    /// - Returns: The blurred image, or `nil` when the content cannot be rendered or filtered.
    private func blurredSnapshot() -> UIImage? {
        let bounds = composition.bounds
        guard bounds.width > 0, bounds.height > 0 else {
            return nil
        }

        // The effect only needs a modest-resolution snapshot, including at huge text sizes.
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(2, 1200 / max(bounds.width, bounds.height))
        format.opaque = false

        let snapshot = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            composition.layer.render(in: context.cgContext)
        }

        // Clamp the image before blurring so its edges do not fade to transparent.
        guard let input = CIImage(image: snapshot),
              let filter = CIFilter(name: "CIGaussianBlur") else {
            return nil
        }

        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(10 * snapshot.scale, forKey: kCIInputRadiusKey)

        // Crop the blur back to the original bounds before creating the overlay image.
        guard let output = filter.outputImage?.cropped(to: input.extent),
              let rendered = CIContext().createCGImage(output, from: input.extent) else {
            return nil
        }

        return UIImage(cgImage: rendered, scale: snapshot.scale, orientation: .up)
    }
}

// MARK: - Page Scroll View

/// Allows vertical dragging to take over touches that began on an option control.
@MainActor
private final class WelcomePageScrollView: UIScrollView {

    /// Cancels a control's pending tap when the user starts scrolling the page.
    override func touchesShouldCancel(in view: UIView) -> Bool {
        // Large Dynamic Type option rows can fill the viewport. A drag beginning on
        // a row must still scroll, while a tap continues to toggle its selection.
        view is UIControl || super.touchesShouldCancel(in: view)
    }
}

// MARK: - Option Row

/// A full-width checkbox control that exposes its title, detail, and selection as one element.
@MainActor
private final class WelcomeOptionRow: UIControl {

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

        // Let touches and accessibility focus belong to the control rather than its labels.
        let labels = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        labels.axis = .vertical
        labels.spacing = 5
        labels.isUserInteractionEnabled = false
        labels.accessibilityElementsHidden = true

        titleLabel.text = option.title
        titleLabel.textColor = appearance.titleColor

        detailLabel.text = option.detail
        detailLabel.textColor = appearance.bodyColor
        detailLabel.isHidden = option.detail == nil

        for label in [titleLabel, detailLabel] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            label.setContentCompressionResistancePriority(.required, for: .vertical)
        }

        // Align the checkbox beside labels that can wrap to any number of lines.
        checkmark.isUserInteractionEnabled = false
        checkmark.isAccessibilityElement = false
        checkmark.contentMode = .scaleAspectFit

        let row = UIStackView(arrangedSubviews: [checkmark, labels])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 14
        row.alignment = .center
        row.isUserInteractionEnabled = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            checkmark.widthAnchor.constraint(equalToConstant: 26),
            checkmark.heightAnchor.constraint(equalToConstant: 26),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64)
        ])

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

    // MARK: - Trait Changes

    /// Refreshes Dynamic Type fonts and resolves the selection border for the current traits.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            updateFonts()
        }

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
        checkmark.image = UIImage(
            systemName: isSelected ? "checkmark.square.fill" : "square",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 25, weight: .medium)
        )
        checkmark.tintColor = isSelected ? appearance.tintColor : appearance.captionColor

        backgroundColor = appearance.tintColor.withAlphaComponent(isSelected ? 0.12 : 0.045)
        layer.borderColor = (
            isSelected ? appearance.tintColor.withAlphaComponent(0.65) : appearance.captionColor.withAlphaComponent(0.25)
        ).resolvedColor(with: traitCollection).cgColor

        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        accessibilityValue = isSelected ? "Selected" : "Not selected"
    }
}
