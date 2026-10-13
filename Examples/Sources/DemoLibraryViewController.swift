//
//  DemoLibraryViewController.swift
//  iComicsExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// A deliberately small host screen showing when onboarding choices take effect.
@MainActor
final class DemoLibraryViewController: UIViewController {

    // MARK: - Private Properties

    /// Whether the host previously committed a request for the demo samples.
    private let samplesQueued: Bool

    /// Asks the host coordinator to create another welcome flow.
    private let onReplay: () -> Void

    /// Keeps the library summary reachable when it exceeds the available height.
    private let scrollView = UIScrollView()

    /// The small app name above the library heading.
    private let eyebrowLabel = UILabel.example("iCOMICS EXAMPLE", style: .caption1, color: IComicsTheme.orange)

    /// The accessible heading identifying the host screen.
    private let titleLabel = UILabel.example("Your library", style: .largeTitle, color: .white)

    /// Starts a fresh welcome flow without changing the host's committed choice.
    private let replayButton = UIButton(type: .system)

    /// The summary's views, kept in their display and accessibility order.
    private var contentViews = [UIView]()

    /// The fixed-height illustration selected for the current library state.
    private var illustrationView: UIView?

    // MARK: - View Creation

    /// Creates a library screen that reflects the host's committed onboarding choice.
    /// - Parameters:
    ///   - samplesQueued: Whether to display the mock sample queue or the empty library.
    ///   - onReplay: The action to perform when the user requests another welcome flow.
    init(samplesQueued: Bool, onReplay: @escaping () -> Void) {
        self.samplesQueued = samplesQueued
        self.onReplay = onReplay
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    /// Uses light status bar content over the example's dark background.
    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    /// Builds a scrollable library summary and the onboarding replay control.
    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = IComicsTheme.background
        view.accessibilityIdentifier = "icomics.library"
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(scrollView)

        // Identify the host screen reached after the welcome flow finishes.
        titleLabel.accessibilityTraits = .header
        contentViews = [eyebrowLabel, titleLabel]

        // Display only the choice committed by the host after Get Started.
        if samplesQueued {
            let covers = SampleCoversView()
            illustrationView = covers
            contentViews.append(covers)

            let queued = UILabel.example("Samples queued", style: .title2, color: .white)
            queued.accessibilityIdentifier = "icomics.samplesQueued"
            contentViews.append(queued)
            contentViews.append(UILabel.example(
                "Your choice reached the host app after Get Started. A real library would show download progress here.",
                style: .body, color: IComicsTheme.secondary
            ))
            contentViews.append(MockQueueView())
        } else {
            let icon = UIImageView(image: UIImage(
                systemName: "books.vertical",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 68, weight: .light)
            ))
            icon.tintColor = IComicsTheme.orange
            icon.contentMode = .center
            illustrationView = icon
            contentViews.append(icon)

            let empty = UILabel.example("Room for your next story", style: .title2, color: .white)
            empty.accessibilityIdentifier = "icomics.emptyLibrary"
            contentViews.append(empty)
            contentViews.append(UILabel.example(
                "Your library is ready. No sample downloads were queued. In the full app, this is where you would import and read your comics.",
                style: .body, color: IComicsTheme.secondary
            ))
        }

        contentViews.append(UILabel.example(
            "This is a WelcomeKit demonstration. The artwork and queue are placeholders; this app doesn’t download or import files.",
            style: .footnote, color: IComicsTheme.quiet
        ))

        // Replaying starts a new flow while keeping the host's committed queue state.
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Replay onboarding"
        configuration.baseBackgroundColor = IComicsTheme.orange
        configuration.baseForegroundColor = .black
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 18, leading: 24, bottom: 18, trailing: 24)
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.titleAlignment = .center
        replayButton.configuration = configuration
        replayButton.titleLabel?.numberOfLines = 0
        replayButton.titleLabel?.adjustsFontForContentSizeCategory = true
        replayButton.accessibilityIdentifier = "icomics.replay"
        replayButton.addTarget(self, action: #selector(replayWelcome), for: .touchUpInside)
        contentViews.append(replayButton)

        contentViews.forEach(scrollView.addSubview)
        configureFonts()
    }

    /// Measures the summary at its current width and gives the scroll view its full content height.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        scrollView.frame = view.bounds.inset(by: view.safeAreaInsets)
        let width = max(0, min(520, scrollView.bounds.width - 48))
        let x = (scrollView.bounds.width - width) / 2
        let fittingSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        var y: CGFloat = 32

        for (index, content) in contentViews.enumerated() {
            let height: CGFloat
            if content === illustrationView {
                height = samplesQueued ? 240 : 160
            } else if content === replayButton {
                height = replayButtonHeight(for: width)
            } else {
                height = ceil(content.sizeThatFits(fittingSize).height)
            }

            content.frame = CGRect(x: x, y: y, width: width, height: height)
            y += height
            if index < contentViews.count - 1 {
                y += content === titleLabel ? 32 : 20
            }
        }

        scrollView.contentSize = CGSize(width: scrollView.bounds.width,
                                        height: max(scrollView.bounds.height, y + 32))
    }

    /// Remeasures the summary when the user's preferred text size changes.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configureFonts()
            view.setNeedsLayout()
        }
    }

    // MARK: - Content Sizing

    /// Scales the custom heading fonts and keeps the replay button's font predictable when measuring it.
    private func configureFonts() {
        eyebrowLabel.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: .systemFont(ofSize: 12), compatibleWith: traitCollection
        )
        titleLabel.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
            for: .systemFont(ofSize: 36, weight: .bold), compatibleWith: traitCollection
        )

        let buttonFont = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        replayButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = buttonFont
            return attributes
        }
    }

    /// Measures the button's wrapped title before adding its vertical content insets.
    private func replayButtonHeight(for width: CGFloat) -> CGFloat {
        let title = replayButton.configuration?.title ?? ""
        let font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        let textBounds = (title as NSString).boundingRect(
            with: CGSize(width: max(0, width - 48), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil
        )
        return max(54, ceil(textBounds.height) + 36)
    }

    // MARK: - Actions

    /// Passes the replay request to the host coordinator.
    @objc private func replayWelcome() {
        onReplay()
    }
}

/// A static queue card demonstrating where host-owned downloads would appear.
@MainActor
private final class MockQueueView: UIView {

    // MARK: - Private Properties

    /// The sample titles and their explanatory placeholder status.
    private let labels = ["Orbit", "Wilds", "Spark"].map { title in
        UILabel.example("\(title)  ·  Queued (demo)", style: .subheadline, color: IComicsTheme.secondary)
    }

    // MARK: - View Creation

    /// Creates the queue's background and its multiline status labels.
    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = IComicsTheme.card
        layer.cornerRadius = 16
        labels.forEach(addSubview)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Includes wrapped labels, row spacing, and the card's outer padding.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let textSize = CGSize(width: max(0, size.width - 36), height: .greatestFiniteMagnitude)
        let textHeight = labels.reduce(CGFloat(0)) { $0 + ceil($1.sizeThatFits(textSize).height) }
        return CGSize(width: size.width, height: textHeight + CGFloat(labels.count - 1) * 16 + 36)
    }

    /// Positions every queue entry at its full text height.
    override func layoutSubviews() {
        super.layoutSubviews()

        let width = max(0, bounds.width - 36)
        let textSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        var y: CGFloat = 18

        for label in labels {
            let height = ceil(label.sizeThatFits(textSize).height)
            label.frame = CGRect(x: 18, y: y, width: width, height: height)
            y += height + 16
        }
    }
}
