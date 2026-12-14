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
        // Start the first page as the presentation zoom settles.
        let welcome = self.makeWelcome(entrance: WelcomeEntrance(delay: 0.45))
        self.navigationController.present(welcome, animated: true)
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
        let welcome = makeWelcome(entrance: WelcomeEntrance(delay: 0.15))

        // Give UIKit the full navigation stack before it lays out the large title.
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.setViewControllers([home], animated: false)

        // UIKit can draw the window before it installs the sheet. Match the welcome
        // canvas from the first frame, including in Dark Mode.
        window.backgroundColor = ExampleTheme.background
        navigationController.view.alpha = 0
        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        navigationController.present(welcome, animated: false) { [navigationController] in
            // Finish sizing the background before revealing the app around a floating sheet.
            UIView.performWithoutAnimation {
                welcome.view.layoutIfNeeded()
                navigationController.view.alpha = 1
            }
        }
    }

    /// Each presentation starts with a fresh set of pages and choices.
    private func makeWelcome(entrance: WelcomeEntrance) -> WelcomeViewController {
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
