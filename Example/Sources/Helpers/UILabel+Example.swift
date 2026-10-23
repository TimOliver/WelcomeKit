//
//  UILabel+Example.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

@MainActor
extension UILabel {

    /// Creates a multiline label that follows the user's preferred text size.
    /// - Parameters:
    ///   - text: The label's displayed text.
    ///   - style: The Dynamic Type text style used to select its font.
    ///   - color: The text color.
    static func example(_ text: String, style: UIFont.TextStyle, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}
