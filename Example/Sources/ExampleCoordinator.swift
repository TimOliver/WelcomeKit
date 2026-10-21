//
//  ExampleCoordinator.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Presents the welcome flow over the app and shows its result without persisting demo state.
@MainActor
final class ExampleCoordinator {

    // MARK: - Private Properties

    /// The scene's window, containing the home screen the welcome flow presents over.
    private let window: UIWindow

    /// Shows the latest result and starts the flow again.
    private lazy var home = DemoHomeViewController { [weak self] in
        self?.presentWelcome(animated: true)
    }

    /// Hosts the home screen beneath a standard large navigation title.
    private lazy var navigationController: UINavigationController = {
        let navigationController = UINavigationController(rootViewController: home)
        navigationController.navigationBar.prefersLargeTitles = true
        return navigationController
    }()

    // MARK: - Initialization

    /// Creates a coordinator for the scene's window.
    init(window: UIWindow) {
        self.window = window
    }

    // MARK: - Screen Presentation

    /// Installs the home screen, then presents the welcome flow over it straight away. Call once
    /// the window is visible, since only a visible view controller can present another.
    func start() {
        window.rootViewController = navigationController
        presentWelcome(animated: false)
    }

    /// Creates fresh pages and unchecked choices on launch or when the user starts over.
    /// WelcomeKit chooses the presentation: a centered sheet on wide screens, full screen on narrow ones.
    /// - Parameter animated: Whether to animate the presentation. The first flow appears at launch
    ///   without animating, so the app opens straight into it.
    private func presentWelcome(animated: Bool) {
        // Build a new controller each time, so no choices carry over from an earlier flow.
        let welcomeViewController = WelcomeViewController(
            pages: ExampleWelcome.pages(),
            appearance: ExampleWelcome.appearance()
        )

        // Receive the outcome, then present the flow over the home screen.
        welcomeViewController.delegate = self
        navigationController.present(welcomeViewController, animated: animated)
    }
}

// MARK: - Welcome View Controller Delegate

extension ExampleCoordinator: WelcomeViewControllerDelegate {

    /// Shows the finished flow's result behind it, then dismisses the flow.
    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome) {
        home.show(outcome)
        controller.dismiss(animated: true)
    }
}
