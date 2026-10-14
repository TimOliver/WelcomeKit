//
//  ExampleCoordinator.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Presents the welcome flow and its result without persisting demo state.
@MainActor
final class ExampleCoordinator {

    // MARK: - Private Properties

    /// The scene's window, containing either onboarding or the result navigation controller.
    private let window: UIWindow

    // MARK: - Initialization

    /// Creates a coordinator for the scene's window.
    init(window: UIWindow) {
        self.window = window
    }

    // MARK: - Screen Presentation

    /// Creates fresh pages and unchecked choices on launch or when the user starts over.
    func start() {
        let welcomeViewController = WelcomeViewController(
            pages: ExampleWelcome.pages(),
            appearance: ExampleWelcome.appearance()
        )
        welcomeViewController.delegate = self
        window.rootViewController = welcomeViewController
    }

    /// Shows exactly what the latest flow returned beneath a standard large navigation title.
    private func showResult(_ outcome: WelcomeOutcome) {
        let result = DemoHomeViewController(outcome: outcome) { [weak self] in
            self?.start()
        }
        let navigationController = UINavigationController(rootViewController: result)
        navigationController.navigationBar.prefersLargeTitles = true
        window.rootViewController = navigationController
    }
}

// MARK: - Welcome View Controller Delegate

extension ExampleCoordinator: WelcomeViewControllerDelegate {

    /// Replaces the finished welcome flow with its result.
    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome) {
        showResult(outcome)
    }
}
