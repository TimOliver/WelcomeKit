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

        // Keep the library usable when larger text exceeds the available height.
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        // Center a width-limited column while allowing it to shrink on small screens.
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 32),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -32),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: scroll.frameLayoutGuide.trailingAnchor, constant: -24),
            stack.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 520)
        ])

        let width = stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -48)
        width.priority = .defaultHigh
        width.isActive = true

        // Identify the host screen reached after the welcome flow finishes.
        let eyebrow = UILabel.example("iCOMICS EXAMPLE", style: .caption1, color: IComicsTheme.orange)
        eyebrow.font = .preferredFont(forTextStyle: .caption1).withSize(12)
        stack.addArrangedSubview(eyebrow)

        let title = UILabel.example("Your library", style: .largeTitle, color: .white)
        title.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 36, weight: .bold))
        title.accessibilityTraits = .header
        stack.addArrangedSubview(title)
        stack.setCustomSpacing(32, after: title)

        // Display only the choice committed by the host after Get Started.
        if samplesQueued {
            let covers = SampleCoversView()
            covers.heightAnchor.constraint(equalToConstant: 240).isActive = true
            stack.addArrangedSubview(covers)

            let queued = UILabel.example("Samples queued", style: .title2, color: .white)
            queued.accessibilityIdentifier = "icomics.samplesQueued"
            stack.addArrangedSubview(queued)
            stack.addArrangedSubview(UILabel.example(
                "Your choice reached the host app after Get Started. A real library would show download progress here.",
                style: .body, color: IComicsTheme.secondary
            ))
            stack.addArrangedSubview(mockQueue())
        } else {
            let icon = UIImageView(image: UIImage(
                systemName: "books.vertical",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 68, weight: .light)
            ))
            icon.tintColor = IComicsTheme.orange
            icon.contentMode = .center
            icon.heightAnchor.constraint(equalToConstant: 160).isActive = true
            stack.addArrangedSubview(icon)

            let empty = UILabel.example("Room for your next story", style: .title2, color: .white)
            empty.accessibilityIdentifier = "icomics.emptyLibrary"
            stack.addArrangedSubview(empty)
            stack.addArrangedSubview(UILabel.example(
                "Your library is ready. No sample downloads were queued. In the full app, this is where you would import and read your comics.",
                style: .body, color: IComicsTheme.secondary
            ))
        }

        stack.addArrangedSubview(UILabel.example(
            "This is a WelcomeKit demonstration. The artwork and queue are placeholders; this app doesn’t download or import files.",
            style: .footnote, color: IComicsTheme.quiet
        ))

        // Replaying starts a new flow while keeping the host's committed queue state.
        let replay = UIButton(type: .system)
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Replay onboarding"
        configuration.baseBackgroundColor = IComicsTheme.orange
        configuration.baseForegroundColor = .black
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 18, leading: 24, bottom: 18, trailing: 24)
        replay.configuration = configuration
        replay.titleLabel?.adjustsFontForContentSizeCategory = true
        replay.accessibilityIdentifier = "icomics.replay"
        replay.addTarget(self, action: #selector(replayWelcome), for: .touchUpInside)
        stack.addArrangedSubview(replay)
    }

    // MARK: - Mock Queue

    /// Creates a static queue card to demonstrate where host-owned downloads would appear.
    private func mockQueue() -> UIView {
        let card = UIView()
        card.backgroundColor = IComicsTheme.card
        card.layer.cornerRadius = 16

        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 16

        for title in ["Orbit", "Wilds", "Spark"] {
            let label = UILabel.example("\(title)  ·  Queued (demo)", style: .subheadline, color: IComicsTheme.secondary)
            rows.addArrangedSubview(label)
        }

        card.install(rows, insets: NSDirectionalEdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18))
        return card
    }

    // MARK: - Actions

    /// Passes the replay request to the host coordinator.
    @objc private func replayWelcome() {
        onReplay()
    }
}
