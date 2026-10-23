//
//  DemoHomeViewController.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Shows the latest welcome result and lets the user start another flow.
@MainActor
final class DemoHomeViewController: UIViewController {

    // MARK: - Private Properties

    /// Creates a fresh welcome flow when the user taps Start Over.
    private let onStartOver: () -> Void

    /// Keeps the result and button reachable at larger text sizes.
    private let scrollView = UIScrollView()

    /// Displays the completed choice, or indicates that the flow was skipped.
    private let resultLabel = UILabel()

    /// Starts a new flow with its default selections.
    private let startOverButton = UIButton(type: .system)

    // MARK: - View Creation

    /// Creates the screen the welcome flow presents over. It shows no result until the first flow finishes.
    init(onStartOver: @escaping () -> Void) {
        self.onStartOver = onStartOver
        super.init(nibName: nil, bundle: nil)

        // Use a large title, and keep the result hidden until there is one to show.
        title = "WelcomeKit"
        navigationItem.largeTitleDisplayMode = .always
        resultLabel.isHidden = true
    }

    /// Summarizes the latest outcome without carrying choices over from earlier flows.
    /// - Parameter outcome: What the most recent welcome flow returned.
    func show(_ outcome: WelcomeOutcome) {
        // Describe the sample choice, or note that the user skipped the flow.
        switch outcome {
        case .completed(let answers):
            let selected = answers[.addSamples] == true
            resultLabel.text = "Add starter projects: \(selected ? "Yes" : "No")"
        case .skipped:
            resultLabel.text = "Skipped"
        }

        // Reveal the label and remeasure it, since its text may now wrap differently.
        resultLabel.isHidden = false
        view.setNeedsLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    /// Adds the result and a standard button beneath the navigation bar's large title.
    override func viewDidLoad() {
        super.viewDidLoad()

        // Fill the screen with a scroll view that bounces even when its content fits.
        view.backgroundColor = .systemBackground
        view.accessibilityIdentifier = "example.home"

        // Let the content column set the view's margins, which are shared with the navigation bar,
        // so the large title lines up with the result and button below it.
        viewRespectsSystemMinimumLayoutMargins = false
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        // Show the result in multiline body text that follows Dynamic Type.
        resultLabel.font = .preferredFont(forTextStyle: .body)
        resultLabel.adjustsFontForContentSizeCategory = true
        resultLabel.numberOfLines = 0
        resultLabel.accessibilityIdentifier = "example.result"
        scrollView.addSubview(resultLabel)

        // Configure a large filled button whose title can wrap at larger text sizes.
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Start Over"
        configuration.buttonSize = .large
        configuration.titleLineBreakMode = .byWordWrapping
        startOverButton.configuration = configuration
        startOverButton.titleLabel?.adjustsFontForContentSizeCategory = true
        startOverButton.titleLabel?.numberOfLines = 0
        startOverButton.accessibilityIdentifier = "example.startOver"
        startOverButton.addTarget(self, action: #selector(startOver), for: .touchUpInside)
        scrollView.addSubview(startOverButton)
    }

    /// Sets the side margins to a centered column of up to 520 points, clear of the safe area.
    /// The navigation bar receives the same leading margin, so the large title starts at the
    /// same edge as the content.
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()

        // The margins are added to the safe area, so measure the column within it.
        let safeWidth = view.bounds.inset(by: view.safeAreaInsets).width
        let inset = max(24, (safeWidth - 520) / 2)
        let margins = NSDirectionalEdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset)

        // Only update on change, since new margins trigger another layout pass.
        if view.directionalLayoutMargins != margins {
            view.directionalLayoutMargins = margins
        }

        // The bar doesn't adopt the view's margins by itself, so give it the same leading inset.
        // Only the leading edge is used, since UIKit lays out the bar's buttons on the trailing side.
        if let navigationBar = navigationController?.navigationBar,
           navigationBar.directionalLayoutMargins.leading != inset {
            navigationBar.directionalLayoutMargins.leading = inset
        }
    }

    /// Measures both controls at the available width and lets UIKit adjust for the navigation bar.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // Fill the column between the view's margins, which the large title shares.
        scrollView.frame = view.bounds
        let width = max(0, view.bounds.width - view.layoutMargins.left - view.layoutMargins.right)
        let x = view.layoutMargins.left
        let fittingSize = CGSize(width: width, height: .greatestFiniteMagnitude)

        // Place the result label at the top of the column.
        let resultHeight = ceil(resultLabel.sizeThatFits(fittingSize).height)
        resultLabel.frame = CGRect(x: x, y: 24, width: width, height: resultHeight)

        // Place the button below the result, keeping at least a 44-point touch target.
        let buttonHeight = max(44, ceil(startOverButton.sizeThatFits(fittingSize).height))
        startOverButton.frame = CGRect(x: x, y: resultLabel.frame.maxY + 24,
                                       width: width, height: buttonHeight)

        // Let the content scroll once the button extends past the bottom of the screen.
        scrollView.contentSize = CGSize(width: scrollView.bounds.width,
                                        height: startOverButton.frame.maxY + 24)
    }

    /// Remeasures the controls after UIKit updates their Dynamic Type fonts.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            view.setNeedsLayout()
        }
    }

    // MARK: - Actions

    /// Asks the coordinator to present fresh page definitions.
    @objc private func startOver() {
        onStartOver()
    }
}
