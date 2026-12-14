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

    // MARK: - Result Rows

    /// One row of the result section.
    private enum Row {

        /// Invites the user to present the flow, before any flow has finished.
        case placeholder

        /// A named part of the outcome, with its value on the trailing side.
        /// - Parameters:
        ///   - title: The name of the reported value.
        ///   - value: The value the flow returned.
        ///   - color: The value's text color.
        ///   - identifier: The row's accessibility identifier, used by the UI tests.
        case value(title: String, value: String, color: UIColor, identifier: String)
    }

    // MARK: - Private Properties

    /// Presents a fresh welcome flow when the user taps the button.
    private let onPresent: () -> Void

    /// The inset grouped table that hosts the description, results, and button.
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    /// Explains what WelcomeKit does, in the table's header above the results.
    private let descriptionLabel = UILabel.example(
        "WelcomeKit presents a polished, multi-page welcome flow in your UIKit app, " +
        "complete with custom media, options, and support for every screen size.",
        style: .body, color: ExampleTheme.secondary
    )

    /// Holds the description as the table's header view.
    private let headerView = UIView()

    /// Holds the button as the table's footer view.
    private let footerView = UIView()

    /// Presents a new flow with its default selections.
    private let presentButton = UIButton(type: .system)

    /// The rows describing the latest outcome. Before any flow finishes, a placeholder.
    private var rows: [Row] = [.placeholder]

    // MARK: - View Creation

    /// Creates the screen the welcome flow presents over. It shows a placeholder until the first flow finishes.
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
        // Report the status, and the sample choice when the user completed the flow.
        switch outcome {
        case .completed(let answers):
            let selected = answers[.addSamples] == true
            rows = [
                .value(title: "Status", value: "Completed", color: .systemGreen,
                       identifier: "example.result.status"),
                .value(title: "Starter projects", value: selected ? "Added" : "Not added",
                       color: .secondaryLabel, identifier: "example.result.samples")
            ]
        case .skipped:
            rows = [
                .value(title: "Status", value: "Skipped", color: .secondaryLabel,
                       identifier: "example.result.status")
            ]
        }

        // Show the new rows, and retitle the button now that a flow has run.
        // Before the view loads, viewDidLoad applies both instead.
        guard isViewLoaded else { return }
        tableView.reloadData()
        updateButtonTitle()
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
        // so the large title lines up with the description and the inset section below it.
        viewRespectsSystemMinimumLayoutMargins = false

        // Introduce the library above the results, in secondary text that follows Dynamic Type.
        headerView.addSubview(descriptionLabel)
        tableView.tableHeaderView = headerView

        // Configure a large filled button whose title can wrap at larger text sizes.
        var configuration = UIButton.Configuration.filled()
        configuration.buttonSize = .large
        configuration.cornerStyle = .capsule
        configuration.titleLineBreakMode = .byWordWrapping
        presentButton.configuration = configuration
        presentButton.titleLabel?.adjustsFontForContentSizeCategory = true
        presentButton.titleLabel?.numberOfLines = 0
        presentButton.accessibilityIdentifier = "example.present"
        presentButton.addTarget(self, action: #selector(presentWelcome), for: .touchUpInside)
        footerView.addSubview(presentButton)
        tableView.tableFooterView = footerView
        updateButtonTitle()
    }

    /// Sets the side margins to a centered column of up to 520 points, clear of the safe area.
    /// The inset grouped section follows these margins, and the navigation bar receives the same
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

        // Place the button below the results, keeping at least a 50-point touch target.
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

    /// Invites the user to present the flow for the first time, or to present it again once it has run.
    private func updateButtonTitle() {
        let hasResult: Bool
        if case .placeholder = rows.first { hasResult = false } else { hasResult = true }
        presentButton.configuration?.title = hasResult ? "Present Again" : "Present WelcomeKit"
    }

    // MARK: - Actions

    /// Asks the coordinator to present fresh page definitions.
    @objc private func presentWelcome() {
        onPresent()
    }
}

// MARK: - Table View Data Source

extension DemoHomeViewController: UITableViewDataSource {

    /// A single section lists the result.
    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    /// One row per reported value, or the placeholder before any flow finishes.
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    /// Labels the section with the standard grouped header style.
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "Result"
    }

    /// Configures a centered placeholder, or a value row with its value on the trailing side.
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)

        switch rows[indexPath.row] {
        case .placeholder:
            // Center a short invitation in secondary text, padded like a taller row.
            var content = UIListContentConfiguration.cell()
            content.text = "Present the welcome flow to see the options it returns."
            content.textProperties.color = .secondaryLabel
            content.textProperties.alignment = .center
            content.directionalLayoutMargins.top = 16
            content.directionalLayoutMargins.bottom = 16
            cell.contentConfiguration = content
            cell.accessibilityIdentifier = "example.result.placeholder"
            cell.accessibilityLabel = nil
            cell.accessibilityValue = nil

        case let .value(title, value, color, identifier):
            // Show the name on the leading side and its value on the trailing side.
            var content = UIListContentConfiguration.valueCell()
            content.text = title
            content.secondaryText = value
            content.secondaryTextProperties.color = color
            cell.contentConfiguration = content

            // Expose the value separately from its name, so VoiceOver and the UI tests can read it.
            cell.accessibilityIdentifier = identifier
            cell.accessibilityLabel = title
            cell.accessibilityValue = value
        }
        return cell
    }
}
