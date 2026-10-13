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

    /// The window containing either the welcome flow or the demo home screen.
    var window: UIWindow?

    /// The host's owner of first-run policy, persistence, and screen transitions.
    private var coordinator: ExampleCoordinator?

    // MARK: - Scene Lifecycle

    /// Attaches the host window to its scene and displays the appropriate initial screen.
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .dark
        window.tintColor = ExampleTheme.accent

        // Retain the coordinator before presenting its first screen.
        let coordinator = ExampleCoordinator(window: window)
        self.window = window
        self.coordinator = coordinator

        coordinator.start()
        window.makeKeyAndVisible()
    }
}
