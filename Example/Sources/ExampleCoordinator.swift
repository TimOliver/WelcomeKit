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
        do {
            window.rootViewController = try WelcomeViewController(
                pages: ExampleWelcome.pages(),
                appearance: ExampleWelcome.appearance()
            ) { [weak self] outcome in
                self?.showResult(outcome)
            }
        } catch {
            fatalError("The example's static page definitions must be valid: \(error)")
        }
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
