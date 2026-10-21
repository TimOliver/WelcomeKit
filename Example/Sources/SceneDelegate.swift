//
//  SceneDelegate.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// Creates the scene's window and keeps its onboarding coordinator alive.
@MainActor
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    // MARK: - Properties

    /// The window containing either the welcome flow or its result.
    var window: UIWindow?

    /// The host's owner of the welcome and result screens.
    private var coordinator: ExampleCoordinator?

    // MARK: - Scene Lifecycle

    /// Attaches the host window to its scene and displays the appropriate initial screen.
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        // Match the welcome flow's dark palette and accent across the whole window.
        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .dark
        window.tintColor = ExampleTheme.accent

        // Retain the coordinator, and show the window before it presents the welcome flow.
        let coordinator = ExampleCoordinator(window: window)
        self.window = window
        self.coordinator = coordinator

        window.makeKeyAndVisible()
        coordinator.start()
    }
}
