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
        guard let self else { return }
        self.navigationController.present(self.makeWelcome(), animated: true)
    }

    /// Presents the initial flow and hosts the result under a large navigation title.
    private let navigationController = UINavigationController()

    // MARK: - Initialization

    /// Creates a coordinator for the scene's window.
    init(window: UIWindow) {
        self.window = window
    }

    // MARK: - Screen Presentation

    /// Keep the launch background in place until UIKit installs the welcome sheet.
    func start() {
        // Allow time for SpringBoard's launch crossfade before the first page animates in.
        let welcome = makeWelcome(entrance: WelcomeEntrance(delay: 0.11))
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.view.backgroundColor = .systemBackground
        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        // UIKit can render the presenter before a nonanimated presentation completes.
        // Install the result screen behind the sheet only once it covers the window.
        navigationController.present(welcome, animated: false) { [self] in
            navigationController.setViewControllers([home], animated: false)
        }
    }

    /// Each presentation starts with a fresh set of pages and choices.
    private func makeWelcome(entrance: WelcomeEntrance = .standard) -> WelcomeViewController {
        let welcome = WelcomeViewController(pages: ExampleWelcome.pages(),
                                            appearance: ExampleWelcome.appearance(),
                                            entrance: entrance)
        welcome.delegate = self
        return welcome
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
