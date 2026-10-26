//
//  ExampleTheme.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// The welcome flow's colors and the example's shared accent.
@MainActor
enum ExampleTheme {

    // MARK: - Colors

    /// The dark canvas behind the welcome pages. A floating sheet is elevated above the app, so it
    /// uses a lighter shade, like the system's elevated backgrounds, to stand apart from what's behind it.
    static let background = elevating(base: UIColor(white: 0.07, alpha: 1),
                                      elevated: UIColor(white: 0.11, alpha: 1))

    /// The background used for feature cards, content sources, and options, a step lighter than
    /// the canvas at either level.
    static let card = elevating(base: UIColor(white: 0.12, alpha: 1),
                                elevated: UIColor(white: 0.17, alpha: 1))

    /// The primary accent used for controls and illustrations.
    static let accent = UIColor.systemIndigo

    /// The color of supporting body text.
    static let secondary = UIColor(white: 0.68, alpha: 1)

    /// The color of captions and less prominent explanations.
    static let quiet = UIColor(white: 0.52, alpha: 1)

    // MARK: - Helpers

    /// A color that switches to a lighter shade in elevated content, such as a floating sheet.
    /// - Parameters:
    ///   - base: The color for content at the base level, such as a full-screen flow.
    ///   - elevated: The color for content elevated above the app.
    private static func elevating(base: UIColor, elevated: UIColor) -> UIColor {
        UIColor { traits in
            traits.userInterfaceLevel == .elevated ? elevated : base
        }
    }
}
