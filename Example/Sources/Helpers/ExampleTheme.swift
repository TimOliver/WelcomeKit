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

    /// The dark canvas behind the welcome pages.
    static let background = UIColor(white: 0.07, alpha: 1)

    /// The elevated background used for feature cards, content sources, and options.
    static let card = UIColor(white: 0.12, alpha: 1)

    /// The primary accent used for controls and illustrations.
    static let accent = UIColor.systemIndigo

    /// The color of supporting body text.
    static let secondary = UIColor(white: 0.68, alpha: 1)

    /// The color of captions and less prominent explanations.
    static let quiet = UIColor(white: 0.52, alpha: 1)
}
