//
//  ExampleCoordinator.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// First-run policy and mock work belong to the host, outside WelcomeKit.
@MainActor
final class ExampleCoordinator {

    // MARK: - Persistence Keys

    /// User defaults keys owned by this example, rather than by the library.
    private enum Keys {

        /// Whether the user has completed or skipped the initial welcome flow.
        static let handledOnboarding = "WelcomeKitExample.handledOnboarding"

        /// Whether a completed flow has requested the mock sample queue.
        static let queuedSamples = "WelcomeKitExample.queuedSamples"
    }

    // MARK: - Private Properties

    /// The window whose root controller is replaced when onboarding finishes.
    private let window: UIWindow

    /// The persistent store for the host's first-run and mock queue state.
    private let defaults: UserDefaults

    /// The host's committed sample choice, independent of pending welcome answers.
    private var queuedSamples: Bool

    // MARK: - Initialization

    /// Creates a coordinator using the host's window and persistent settings.
    /// - Parameters:
    ///   - window: The window in which to present the welcome flow and home screen.
    ///   - defaults: The store containing the example's first-run settings.
    init(window: UIWindow, defaults: UserDefaults = .standard) {
        self.window = window
        self.defaults = defaults

        // UI tests get a fresh first launch without changing normal first-run policy.
        if ProcessInfo.processInfo.arguments.contains("--uitesting") {
            defaults.removeObject(forKey: Keys.handledOnboarding)
            defaults.removeObject(forKey: Keys.queuedSamples)
        }

        queuedSamples = defaults.bool(forKey: Keys.queuedSamples)
    }

    // MARK: - Screen Presentation

    /// Shows onboarding on first launch, or the home screen once onboarding is handled.
    func start() {
        if defaults.bool(forKey: Keys.handledOnboarding) {
            showHome()
        } else {
            showWelcome()
        }
    }

    /// Builds a fresh welcome flow and routes its final outcome back to the host.
    private func showWelcome() {
        do {
            // Replaying creates new page definitions and fresh pending answers.
            let welcome = try WelcomeViewController(
                pages: ExampleWelcome.pages(),
                appearance: ExampleWelcome.appearance()
            ) { [weak self] outcome in
                self?.finishWelcome(outcome)
            }
            window.rootViewController = welcome
        } catch {
            assertionFailure("The example's static page definitions must be valid: \(error)")
            showHome()
        }
    }

    /// Commits completed choices, records that onboarding was handled, and opens the home screen.
    /// Skipping preserves the sample queue; both outcomes mark onboarding as handled.
    /// - Parameter outcome: The terminal result returned by WelcomeKit.
    private func finishWelcome(_ outcome: WelcomeOutcome) {
        switch outcome {
        case .completed(let answers):
            if answers["samples", "addSamples"] == true {
                // A real host would enqueue idempotent background work here.
                // This prototype records one mock queue and never downloads files.
                queuedSamples = true
                defaults.set(true, forKey: Keys.queuedSamples)
            }
        case .skipped:
            // Discard pending choices; preserve the host's existing queue/settings.
            break
        }

        defaults.set(true, forKey: Keys.handledOnboarding)
        showHome()
    }

    /// Displays the committed sample state and provides a way to replay onboarding.
    private func showHome() {
        window.rootViewController = DemoHomeViewController(
            samplesQueued: queuedSamples,
            onReplay: { [weak self] in
                self?.showWelcome()
            }
        )
    }
}
