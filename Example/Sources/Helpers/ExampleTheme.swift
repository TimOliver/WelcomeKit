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

    /// The canvas behind the welcome pages. In Dark Mode, a floating sheet is elevated above the
    /// app, so it uses a lighter shade, like the system's elevated backgrounds, to stand apart from
    /// what's behind it. In Light Mode, the canvas is white at either level.
    static let background = adaptive(light: UIColor(white: 1, alpha: 1),
                                      dark: UIColor(white: 0.07, alpha: 1),
                                      elevatedDark: UIColor(white: 0.11, alpha: 1))

    /// The background used for feature cards, content sources, and options, a step apart from
    /// the canvas in either appearance and at either level.
    static let card = adaptive(light: UIColor(white: 0.95, alpha: 1),
                               dark: UIColor(white: 0.12, alpha: 1),
                               elevatedDark: UIColor(white: 0.17, alpha: 1))

    /// The primary accent used for controls and illustrations.
    static let accent = UIColor.systemIndigo

    /// The color of supporting body text.
    static let secondary = adaptive(light: UIColor(white: 0.36, alpha: 1),
                                    dark: UIColor(white: 0.68, alpha: 1))

    /// The color of captions and less prominent explanations, still readable against either canvas.
    static let quiet = adaptive(light: UIColor(white: 0.42, alpha: 1),
                                dark: UIColor(white: 0.52, alpha: 1))

    // MARK: - Helpers

    /// A color that follows the interface style, with an optional lighter shade for elevated
    /// content in Dark Mode, such as a floating sheet.
    /// - Parameters:
    ///   - light: The color in Light Mode, at either level.
    ///   - dark: The color in Dark Mode, for content at the base level, such as a full-screen flow.
    ///   - elevatedDark: The color in Dark Mode for content elevated above the app. Defaults to `dark`.
    private static func adaptive(light: UIColor, dark: UIColor, elevatedDark: UIColor? = nil) -> UIColor {
        UIColor { traits in
            guard traits.userInterfaceStyle == .dark else { return light }
            return traits.userInterfaceLevel == .elevated ? (elevatedDark ?? dark) : dark
        }
    }
}
