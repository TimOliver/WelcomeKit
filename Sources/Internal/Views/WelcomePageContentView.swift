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
/// The controller keeps one content view per page for the life of the flow and decides when it is active.
@MainActor
internal final class WelcomePageContentView: UIView {

    // MARK: - Page Configuration

    /// The page displayed by this view.
    private let page: WelcomePage

    /// The colors, fonts, and maximum width supplied by the host.
    private let appearance: WelcomeAppearance

    // MARK: - Content Views

    /// Allows tall content to scroll beneath the controller's navigation controls without moving them.
    private let scrollView = WelcomePageScrollView()

    /// Fills at least the viewport height so shorter content can be vertically centered.
    private let contentContainer = UIView()

    /// Groups the media, text, and option rows for positioning and the entrance animation.
    private let composition = UIView()

    /// The page heading, also used as the destination for accessibility focus.
    private let titleLabel = UILabel()

    /// The optional main description below the heading.
    private let bodyLabel = UILabel()

    /// The optional secondary description below the body.
    private let captionLabel = UILabel()

    /// Option controls indexed by identifier so the controller can restore their selections.
    private var optionRows: [WelcomeOption.ID: WelcomeOptionRow] = [:]

    /// The custom media view created for this page, if one was supplied.
    private var mediaView: (any WelcomeMediaView)?

    // MARK: - Layout and Presentation State

    /// The height returned by the host for the most recently measured media width.
    private var mediaHeight: CGFloat = 240

    /// The width used for the last media measurement; a negative value requests a new measurement.
    private var lastMediaWidth: CGFloat = -1

    /// Whether the controller has activated this page's media lifecycle.
    /// The controller reads this to reactivate a page whose cell was reloaded.
    private(set) var isActive = false

    /// The current welcome entrance animation, retained so it can be interrupted.
    private var entranceAnimator: UIViewPropertyAnimator?

    /// A temporary blurred snapshot that fades away during the welcome entrance.
    private var entranceOverlay: UIImageView?

    /// The element the controller should focus after settling on this page.
    var headingAccessibilityElement: Any? {
        titleLabel
    }

    /// The edges of the page covered by the controller's navigation bar, footer, and safe area.
    /// The page fills its whole cell, but positions and scrolls its content clear of these regions.
    var contentInsets: UIEdgeInsets = .zero {
        didSet {
            guard contentInsets != oldValue else { return }
            scrollView.verticalScrollIndicatorInsets = contentInsets
            setNeedsLayout()
        }
    }

    // MARK: - Initialization

    /// Creates the page's view hierarchy with each option at its configured initial selection.
    /// - Parameters:
    ///   - page: The page to display.
    ///   - appearance: The shared appearance for this welcome flow.
    ///   - onSelectionChanged: Reports an option identifier and its new selection to the controller.
    init(
        page: WelcomePage,
        appearance: WelcomeAppearance,
        onSelectionChanged: @escaping (WelcomeOption.ID, Bool) -> Void
    ) {
        self.page = page
        self.appearance = appearance
        super.init(frame: .zero)

        // Build the shared text and scrolling layout before adding the page's media and options.
        backgroundColor = appearance.backgroundColor
        configureLayout()
        configureText()

        // The media view lives as long as this content view, which lives as long as the flow.
        if let media = page.media {
            let view = media.makeView()
            mediaView = view
            composition.insertSubview(view, at: 0)
        }

        // The rows hold the user's current answers and report every change to the controller.
        for option in page.options {
            let row = WelcomeOptionRow(
                option: option,
                appearance: appearance,
                isSelected: option.initiallySelected
            ) { isSelected in
                onSelectionChanged(option.id, isSelected)
            }
            row.accessibilityIdentifier = "welcome.option.\(page.id.rawValue).\(option.id.rawValue)"
            optionRows[option.id] = row
            composition.addSubview(row)
        }
    }

    /// Page views require their page and selection callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:onSelectionChanged:)")
    }

    // MARK: - Layout and Trait Changes

    /// Measures the page from top to bottom, centering content that fits between the controller's controls.
    override func layoutSubviews() {
        super.layoutSubviews()

        scrollView.frame = bounds

        // Lay out within the region left uncovered by the controller's bar, footer, and safe area.
        let visibleBounds = bounds.inset(by: contentInsets)

        // Keep the same readable width on phones and tablets, with space on both sides.
        let width = min(max(1, appearance.maximumContentWidth), max(0, visibleBounds.width - 48))
        var contentHeight: CGFloat = 0

        if let mediaView {
            updateMediaHeight(forWidth: width)
            mediaView.frame = CGRect(x: 0, y: 0, width: width, height: mediaHeight)
            contentHeight = mediaHeight + 36
        }

        // Hidden descriptions contribute neither height nor spacing.
        let labels = [titleLabel, bodyLabel, captionLabel].filter { !$0.isHidden }
        for (index, label) in labels.enumerated() {
            if index > 0 {
                contentHeight += 16
            }

            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            let height = width > 0 ? ceil(size.height) : 0
            label.frame = CGRect(x: 0, y: contentHeight, width: width, height: height)
            contentHeight += height
        }

        // Read the configuration's order rather than the dictionary's iteration order.
        for (index, option) in page.options.enumerated() {
            guard let row = optionRows[option.id] else {
                continue
            }

            contentHeight += index == 0 ? 24 : 12
            let size = row.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            row.frame = CGRect(x: 0, y: contentHeight, width: width, height: size.height)
            contentHeight += size.height
        }

        // A tall composition scrolls with 24 points of padding above and below it, and can always
        // be scrolled fully clear of the controls that overlap the top and bottom of the page.
        let verticalInsets = contentInsets.top + contentInsets.bottom
        let containerHeight = max(bounds.height, contentHeight + 48 + verticalInsets)
        contentContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: containerHeight)
        let compositionFrame = CGRect(
            x: visibleBounds.minX + (visibleBounds.width - width) / 2,
            y: contentInsets.top + (containerHeight - verticalInsets - contentHeight) / 2,
            width: width,
            height: contentHeight
        )

        // A snapshot from before a resize no longer matches the text and media beneath it.
        if composition.bounds.size != compositionFrame.size {
            endEntranceAnimation()
        }
        composition.frame = compositionFrame
        entranceOverlay?.frame = compositionFrame
        scrollView.contentSize = contentContainer.bounds.size

        // Keep a previous scroll position valid after rotation or a smaller text setting.
        // Leave active gestures alone so the scroll view retains its normal rubber banding.
        if !scrollView.isDragging && !scrollView.isDecelerating {
            let maximumOffset = max(0, containerHeight - scrollView.bounds.height)
            let offset = min(max(0, scrollView.contentOffset.y), maximumOffset)
            scrollView.contentOffset = CGPoint(x: 0, y: offset)
        }
    }

    /// Asks the media view for a new height only when its available width has changed.
    /// - Parameter width: The width the media view will receive in the page composition.
    private func updateMediaHeight(forWidth width: CGFloat) {
        guard let mediaView else {
            return
        }

        // Ignore unlaid-out widths and minor changes that would repeat the same measurement.
        guard width > 0, abs(width - lastMediaWidth) > 0.5 else {
            return
        }

        lastMediaWidth = width

        // Give custom media the same width that its measurement receives.
        mediaView.frame = CGRect(x: 0, y: 0, width: width, height: mediaHeight)
        let preferredHeight = mediaView.preferredHeight(forWidth: width)

        // A bad host sizing result must not introduce an invalid view frame.
        mediaHeight = preferredHeight.isFinite ? max(0, preferredHeight) : 240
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

    // MARK: - Page Lifecycle

    /// Activates the media once the controller has settled on this visible page.
    /// - Parameter animatingEntrance: Whether the flow has granted this page its one-time entrance animation.
    func activate(animatingEntrance: Bool) {
        guard !isActive else {
            return
        }

        isActive = true
        mediaView?.didBecomeActive()

        if animatingEntrance {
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
        mediaView?.didResignActive()
    }

    // MARK: - View Configuration

    /// Creates a vertically centered composition that can grow into scrollable content.
    private func configureLayout() {
        // Keep the page's vertical scrolling independent of the outer horizontal pager.
        scrollView.alwaysBounceVertical = false
        scrollView.isDirectionalLockEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.accessibilityIdentifier = "welcome.content.\(page.id.rawValue)"
        addSubview(scrollView)

        // Separate the scrollable area from the content's preferred width and height.
        scrollView.addSubview(contentContainer)

        // Only the page assigns these frames; custom media can still resize its own children.
        composition.autoresizesSubviews = false
        contentContainer.addSubview(composition)
        composition.addSubview(titleLabel)
        composition.addSubview(bodyLabel)
        composition.addSubview(captionLabel)
    }

    /// Applies the configured text using fonts scaled from the original appearance values.
    private func configureText() {
        // Allow every label to grow vertically at larger accessibility text sizes.
        for label in [titleLabel, bodyLabel, captionLabel] {
            label.numberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.adjustsFontForContentSizeCategory = true
        }

        // The heading always uses the large-title scale and is exposed as an accessibility header.
        titleLabel.text = page.title
        titleLabel.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
            for: appearance.titleFont,
            compatibleWith: traitCollection
        )
        titleLabel.textColor = appearance.titleColor
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.accessibilityIdentifier = "welcome.title.\(page.id.rawValue)"

        // Optional descriptions disappear from the composition when no text was supplied.
        configure(
            bodyLabel,
            text: page.body,
            font: appearance.bodyFont,
            color: appearance.bodyColor,
            style: .body
        )

        configure(
            captionLabel,
            text: page.caption,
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
            overlay.frame = composition.frame
            overlay.isUserInteractionEnabled = false
            overlay.isAccessibilityElement = false
            overlay.accessibilityElementsHidden = true
            overlay.alpha = 0.72
            contentContainer.addSubview(overlay)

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
