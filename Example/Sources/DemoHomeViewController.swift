//
//  DemoHomeViewController.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Describes the library, lists what the latest welcome flow returned, and lets the user present another.
@MainActor
final class DemoHomeViewController: UIViewController {

    // MARK: - Result Sections

    /// Each section shows one labeled value from the latest welcome flow.
    private struct Section {
        let header: String?
        let title: String
        let value: String
        let color: UIColor
        let identifier: String
    }

    // MARK: - Private Properties

    /// Presents a fresh welcome flow when the user taps the button.
    private let onPresent: () -> Void

    /// The inset grouped table that hosts the description, results, and button.
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    /// A short introduction beneath the large navigation title.
    private let descriptionLabel = UILabel.example(
        "A UIKit onboarding demo.", style: .body, color: ExampleTheme.secondary
    )

    /// Holds the description as the table's header view.
    private let headerView = UIView()

    /// Holds the button as the table's footer view.
    private let footerView = UIView()

    /// Presents a new flow with its default selections.
    private let presentButton = UIButton(type: .system)

    /// Leave the results out of the backdrop until the first flow finishes.
    private var sections: [Section] = []

    // MARK: - View Creation

    /// Creates the screen the welcome flow presents over.
    init(onPresent: @escaping () -> Void) {
        self.onPresent = onPresent
        super.init(nibName: nil, bundle: nil)

        // Use a large title above the description.
        title = "WelcomeKit"
        navigationItem.largeTitleDisplayMode = .always
    }

    /// Lists the latest outcome without carrying choices over from earlier flows.
    /// - Parameter outcome: What the most recent welcome flow returned.
    func show(_ outcome: WelcomeOutcome) {
        let completed: Bool
        let projects: String
        switch outcome {
        case .completed(let answers):
            completed = true
            projects = answers[.addSamples] == true ? "Added" : "Not added"
        case .skipped:
            completed = false
            projects = "No selection"
        }

        sections = [
            Section(header: nil, title: "Status", value: completed ? "Completed" : "Skipped",
                    color: completed ? .systemGreen : .secondaryLabel, identifier: "example.result.status"),
            Section(header: "Results", title: "Starter projects", value: projects,
                    color: .secondaryLabel, identifier: "example.result.samples")
        ]

        // Lay out the result and its footer in time for the dismissal.
        guard isViewLoaded else { return }
        tableView.reloadData()
        view.setNeedsLayout()
    }

    /// The example coordinator supplies the action that presents another flow.
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    /// Uses the table as the root view, so the large title collapses as its content scrolls.
    override func loadView() {
        view = tableView
    }

    /// Configures the table, with the description in its header and a standard button in its footer.
    override func viewDidLoad() {
        super.viewDidLoad()

        // Show the result rows on the plain background, without selection.
        view.accessibilityIdentifier = "example.home"
        tableView.allowsSelection = false
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")

        // Let the content column set the view's margins, which are shared with the navigation bar,
        // so the large title lines up with the description and the inset sections below it.
        viewRespectsSystemMinimumLayoutMargins = false

        // Introduce the library above the results, in secondary text that follows Dynamic Type.
        descriptionLabel.accessibilityIdentifier = "example.description"
        headerView.addSubview(descriptionLabel)
        tableView.tableHeaderView = headerView

        // Configure a large filled button whose title can wrap at larger text sizes.
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Present Again"
        configuration.titleAlignment = .center
        configuration.buttonSize = .large
        configuration.cornerStyle = .capsule
        configuration.titleLineBreakMode = .byWordWrapping
        presentButton.configuration = configuration
        presentButton.titleLabel?.adjustsFontForContentSizeCategory = true
        presentButton.titleLabel?.numberOfLines = 0
        presentButton.accessibilityIdentifier = "example.present"
        presentButton.addTarget(self, action: #selector(presentWelcome), for: .touchUpInside)
        footerView.addSubview(presentButton)
    }

    /// Sets the side margins to a centered column of up to 520 points, clear of the safe area.
    /// The inset grouped sections follow these margins, and the navigation bar receives the same
    /// leading margin, so the large title starts at the same edge as the content.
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

        // A compact bar has no large title. Keep its leading margin stable while the
        // table widens in landscape so UIKit can restore the large title on rotation.
        if traitCollection.verticalSizeClass != .compact,
           let navigationBar = navigationController?.navigationBar,
           navigationBar.directionalLayoutMargins.leading != inset {
            navigationBar.directionalLayoutMargins.leading = inset
        }
    }

    /// Sizes the header and footer to their content within the column between the view's margins.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // Fill the column between the view's margins, which the large title shares.
        let width = max(0, view.bounds.width - view.layoutMargins.left - view.layoutMargins.right)
        let x = view.layoutMargins.left
        let fittingSize = CGSize(width: width, height: .greatestFiniteMagnitude)

        // Place the description at the top of the header, leaving a little room above the results.
        let descriptionHeight = ceil(descriptionLabel.sizeThatFits(fittingSize).height)
        descriptionLabel.frame = CGRect(x: x, y: 8, width: width, height: descriptionHeight)
        resize(headerView, height: descriptionLabel.frame.maxY + 16) { tableView.tableHeaderView = $0 }

        // Only install the replay button once there's a result. On wide screens
        // it would otherwise peek out from behind the initial welcome sheet.
        guard !sections.isEmpty else { return }
        let buttonHeight = max(50, ceil(presentButton.sizeThatFits(fittingSize).height))
        presentButton.frame = CGRect(x: x, y: 8, width: width, height: buttonHeight)
        resize(footerView, height: presentButton.frame.maxY + 24) { tableView.tableFooterView = $0 }
    }

    /// Remeasures the header and footer after UIKit updates their Dynamic Type fonts.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            view.setNeedsLayout()
        }
    }

    // MARK: - Private Helpers

    /// Changes a table header or footer view's height, then reinstalls it, since the table
    /// only reads the height of these views when they are assigned.
    /// - Parameters:
    ///   - supplementaryView: The header or footer view to resize.
    ///   - height: The height that fits its content.
    ///   - install: Assigns the view back to the table.
    private func resize(_ supplementaryView: UIView, height: CGFloat, install: (UIView) -> Void) {
        guard supplementaryView.frame.height != height else { return }
        supplementaryView.frame.size.height = height
        install(supplementaryView)
    }

    // MARK: - Actions

    /// Asks the coordinator to present fresh page definitions.
    @objc private func presentWelcome() {
        onPresent()
    }
}

// MARK: - Table View Data Source

extension DemoHomeViewController: UITableViewDataSource {

    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].header
    }

    /// Shows the value on the trailing side and exposes it separately to VoiceOver.
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let section = sections[indexPath.section]
        var content = UIListContentConfiguration.valueCell()
        content.text = section.title
        content.secondaryText = section.value
        content.secondaryTextProperties.color = section.color
        cell.contentConfiguration = content
        cell.accessibilityIdentifier = section.identifier
        cell.accessibilityLabel = section.title
        cell.accessibilityValue = section.value
        return cell
    }
}
