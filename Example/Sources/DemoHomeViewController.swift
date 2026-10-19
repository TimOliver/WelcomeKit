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

        title = "WelcomeKit"
        navigationItem.largeTitleDisplayMode = .always
        resultLabel.isHidden = true
    }

    /// Summarizes the latest outcome without carrying choices over from earlier flows.
    /// - Parameter outcome: What the most recent welcome flow returned.
    func show(_ outcome: WelcomeOutcome) {
        switch outcome {
        case .completed(let answers):
            let selected = answers[.addSamples] == true
            resultLabel.text = "Add starter projects: \(selected ? "Yes" : "No")"
        case .skipped:
            resultLabel.text = "Skipped"
        }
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

        view.backgroundColor = .systemBackground
        view.accessibilityIdentifier = "example.home"
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        resultLabel.font = .preferredFont(forTextStyle: .body)
        resultLabel.adjustsFontForContentSizeCategory = true
        resultLabel.numberOfLines = 0
        resultLabel.accessibilityIdentifier = "example.result"
        scrollView.addSubview(resultLabel)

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

    /// Measures both controls at the available width and lets UIKit adjust for the navigation bar.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        scrollView.frame = view.bounds
        let contentBounds = scrollView.bounds.inset(by: scrollView.adjustedContentInset)
        let width = max(0, min(520, contentBounds.width - 48))
        let x = contentBounds.midX - width / 2
        let fittingSize = CGSize(width: width, height: .greatestFiniteMagnitude)

        let resultHeight = ceil(resultLabel.sizeThatFits(fittingSize).height)
        resultLabel.frame = CGRect(x: x, y: 24, width: width, height: resultHeight)

        let buttonHeight = max(44, ceil(startOverButton.sizeThatFits(fittingSize).height))
        startOverButton.frame = CGRect(x: x, y: resultLabel.frame.maxY + 24,
                                       width: width, height: buttonHeight)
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
