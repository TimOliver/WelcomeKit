//
//  IComicsWelcome.swift
//  iComicsExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// The shared colors used by the welcome flow and its host library screen.
@MainActor
enum IComicsTheme {

    // MARK: - Colors

    /// The dark canvas behind page content and the library.
    static let background = UIColor(white: 0.07, alpha: 1)

    /// The elevated background used for format cards, import rows, and queue items.
    static let card = UIColor(white: 0.12, alpha: 1)

    /// The primary accent used for controls and illustrations.
    static let orange = UIColor(red: 1, green: 0.62, blue: 0.03, alpha: 1)

    /// The color of supporting body text.
    static let secondary = UIColor(white: 0.68, alpha: 1)

    /// The color of captions and less prominent explanations.
    static let quiet = UIColor(white: 0.52, alpha: 1)
}

/// Defines the example's four-page welcome flow and its visual appearance.
@MainActor
enum IComicsWelcome {

    // MARK: - Appearance

    /// Creates the dark iComics appearance, using base fonts that WelcomeKit scales for Dynamic Type.
    static func appearance() -> WelcomeAppearance {
        var appearance = WelcomeAppearance()

        // Apply the same palette used by the host library screen.
        appearance.backgroundColor = IComicsTheme.background
        appearance.tintColor = IComicsTheme.orange
        appearance.titleColor = .white
        appearance.bodyColor = IComicsTheme.secondary
        appearance.captionColor = IComicsTheme.quiet
        appearance.buttonTextColor = .black

        // Supply unscaled fonts so the library can adapt to the current text size.
        appearance.titleFont = .systemFont(ofSize: 34, weight: .bold)
        appearance.bodyFont = .systemFont(ofSize: 17)
        appearance.captionFont = .systemFont(ofSize: 13)
        appearance.maximumContentWidth = 520
        return appearance
    }

    // MARK: - Page Definitions

    /// Creates a fresh set of pages with an initially unchecked sample choice.
    /// Page and option identifiers also serve as the host's keys when reading the final answers.
    static func pages() -> [WelcomePage] {
        [
            // Introduce the app with the welcome template's one-time content reveal.
            WelcomePage(
                id: "welcome",
                template: .welcome(WelcomeContent(
                    title: "Welcome to iComics",
                    body: "A fast, focused reader for the comics you already own.",
                    media: WelcomeMedia(
                        makeView: { AppIconMediaView() },
                        preferredHeight: { _, width in
                            min(width * 0.8, 290)
                        }
                    )
                ))
            ),

            // Explain supported files using a media view sized by Auto Layout.
            WelcomePage(
                id: "formats",
                template: .information(WelcomeContent(
                    title: "Made for\nDRM-free comics",
                    body: emphasized(
                        "iComics opens standard comic files. It’s a reader, not a store, and can’t open copy-protected purchases. DRM-free describes protection, not price.",
                        phrase: "a reader, not a store"
                    ),
                    media: fittingMedia { FormatGridView() }
                ))
            ),

            // Show the host's import methods and lead into the optional samples.
            WelcomePage(
                id: "import",
                template: .information(WelcomeContent(
                    title: "Bring your\nown collection",
                    body: "Your library is made of your files. Add them from wherever you keep them, and read on your device.",
                    caption: "No comics yet? No problem. We’ll offer you a few free samples to try.",
                    media: fittingMedia { ImportMethodsView() }
                ))
            ),

            // Keep the sample choice pending until the user taps Get Started.
            WelcomePage(
                id: "samples",
                template: .options(WelcomeOptions(
                    content: WelcomeContent(
                        title: "Start with\nsomething to read",
                        body: "Try a small starter collection and make yourself at home. Adding samples is optional.",
                        caption: "Demo artwork and sample queue. No files are downloaded in this example.",
                        media: WelcomeMedia(
                            makeView: { SampleCoversView() },
                            preferredHeight: { _, width in
                                min(width * 0.74, 280)
                            }
                        )
                    ),
                    choices: [WelcomeOption(
                        id: "addSamples",
                        title: "Add these comics to my library",
                        detail: "They’ll download after you tap Get Started.",
                        initiallySelected: false
                    )]
                ))
            )
        ]
    }

    // MARK: - Content Helpers

    /// Wraps a native view whose Auto Layout content determines its height at the available width.
    /// - Parameter makeView: Creates the native view to measure and display.
    private static func fittingMedia(makeView: @escaping () -> UIView) -> WelcomeMedia {
        WelcomeMedia(makeView: makeView, preferredHeight: { view, width in
            view.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
        })
    }

    /// Highlights a phrase while leaving the remaining text styled by the welcome appearance.
    /// - Parameters:
    ///   - text: The complete body text to display.
    ///   - phrase: The portion of the text to draw in semibold white type.
    private static func emphasized(_ text: String, phrase: String) -> WelcomeText {
        let attributed = NSMutableAttributedString(string: text)
        attributed.addAttributes([
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold),
            .foregroundColor: UIColor.white
        ], range: (text as NSString).range(of: phrase))
        return .attributed(attributed)
    }
}
