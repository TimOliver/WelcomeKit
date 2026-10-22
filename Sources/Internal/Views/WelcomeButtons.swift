//
//  WelcomeButtons.swift
//
//  Copyright 2026 Timothy Oliver. All rights reserved.
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//  OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
//  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
//  IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

import UIKit

/// Builds and restyles the flow's buttons. The controls overlay owns them, wires their actions,
/// and places them; this only decides how they look.
@MainActor
internal enum WelcomeButtons {

    // MARK: - Navigation Buttons

    /// Creates Back: a mirrored chevron in a 44-point circle, with its title for VoiceOver and the
    /// Large Content Viewer.
    /// - Parameter title: The localized title, which the button doesn't display.
    /// - Returns: The configured button, without an action.
    static func makeBack(title: String) -> UIButton {
        // The backward chevron mirrors automatically in right-to-left interfaces.
        let chevron = UIImage(systemName: "chevron.backward")
        var configuration = navigationConfiguration()
        configuration.image = chevron
        configuration.contentInsets = .zero
        let button = makeNavigationButton(configuration: configuration, title: title, identifier: "welcome.back")
        button.largeContentImage = chevron

        // The chevron alone is shorter than Skip's title, and a button's background only reaches
        // its natural size, so Back is padded out to the same 44-point circle that Skip's capsule
        // reaches, rather than drawing a smaller background inside its touch target.
        // Measured twice: the style's minimum size masks the chevron's true size on the first pass.
        var insets = NSDirectionalEdgeInsets.zero
        for _ in 0..<2 {
            button.configuration?.contentInsets = insets
            let natural = button.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude,
                                                     height: CGFloat.greatestFiniteMagnitude))
            insets.top += max(0, (44 - natural.height) / 2)
            insets.bottom = insets.top
            insets.leading += max(0, (44 - natural.width) / 2)
            insets.trailing = insets.leading
        }
        button.configuration?.contentInsets = insets
        return button
    }

    /// Creates Skip, showing its title in a capsule until `setSkip(_:showsIcon:title:)` swaps it for an icon.
    /// - Parameter title: The localized title.
    /// - Returns: The configured button, without an action.
    static func makeSkip(title: String) -> UIButton {
        // A little more room around Skip's title than the system gives a capsule.
        var configuration = navigationConfiguration()
        configuration.title = title
        configuration.contentInsets.leading += 4
        configuration.contentInsets.trailing += 4
        return makeNavigationButton(configuration: configuration, title: title, identifier: "welcome.skip")
    }

    /// Shows Skip as an icon, which fits the narrow gutter, or as its title. A double chevron
    /// reads as jumping ahead, pairs with Back's single chevron, and, unlike a close button, isn't
    /// expected on the final page, where Skip is hidden.
    /// - Parameters:
    ///   - button: The Skip button.
    ///   - showsIcon: Whether to show the icon.
    ///   - title: The localized title to show otherwise.
    static func setSkip(_ button: UIButton, showsIcon: Bool, title: String) {
        guard showsIcon != (button.configuration?.image != nil) else { return }

        // The forward double chevron mirrors automatically in right-to-left interfaces.
        let image = showsIcon ? UIImage(systemName: "chevron.forward.2") : nil
        button.configuration?.title = showsIcon ? nil : title
        button.configuration?.image = image
        button.largeContentImage = image
    }

    /// The appearance Back and Skip share: Liquid Glass where available, with fixed-size titles.
    private static func navigationConfiguration() -> UIButton.Configuration {
        // Use Liquid Glass where it's available, and a blurred capsule on earlier releases.
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = .glass()
        } else {
            // Earlier releases draw capsules over a blur because page content can scroll beneath them.
            configuration = .plain()
            configuration.cornerStyle = .capsule
            configuration.background.visualEffect = UIBlurEffect(style: .systemThinMaterial)
        }

        // Share one foreground color, button size, and symbol weight across both buttons.
        configuration.baseForegroundColor = .label
        configuration.buttonSize = .medium
        configuration.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)

        // Like bar items, the titles don't grow with Dynamic Type. The Large Content
        // Viewer shows them enlarged when people with large text sizes press and hold.
        let font = UIFont.systemFont(ofSize: 19, weight: .regular)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = font
            return result
        }
        return configuration
    }

    /// Wraps a navigation configuration in a button with its accessibility and Large Content Viewer support.
    private static func makeNavigationButton(configuration: UIButton.Configuration, title: String,
                                             identifier: String) -> UIButton {
        // A system button, as before, which dims its content while pressed.
        let button = UIButton(type: .system)
        button.configuration = configuration
        button.accessibilityIdentifier = identifier
        button.accessibilityLabel = title
        button.showsLargeContentViewer = true
        button.largeContentTitle = title
        button.addInteraction(UILargeContentViewerInteraction())
        return button
    }

    // MARK: - Primary Button

    /// Creates Continue and Get Started: a filled capsule in the inherited tint, with room for larger text.
    /// - Parameter textColor: The title's color.
    /// - Returns: The configured button, without a title, font, or action.
    static func makePrimary(textColor: UIColor) -> UIButton {
        // An unset background color lets UIKit use the button's inherited tint.
        var configuration = UIButton.Configuration.filled()
        configuration.baseForegroundColor = textColor
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .large
        configuration.titleAlignment = .center
        configuration.titleLineBreakMode = .byWordWrapping

        // A system button, as before, which dims its content while pressed.
        let button = UIButton(type: .system)
        button.configuration = configuration
        button.accessibilityIdentifier = "welcome.primary"
        return button
    }

    /// Applies the scaled headline font for the current Dynamic Type size to the primary button.
    /// - Parameters:
    ///   - button: The primary button.
    ///   - traits: The traits whose text size the font follows.
    static func applyPrimaryFont(to button: UIButton, for traits: UITraitCollection) {
        // Supply the font through the configuration, so every button state keeps it.
        let headlineFont = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traits)
        button.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = headlineFont
            return result
        }

        // Let the title wrap and stay centered at large sizes.
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.titleLabel?.textAlignment = .center
    }
}
