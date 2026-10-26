//
//  ExampleWelcome.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// The example's option identifiers, shared by the page definitions and the result screen.
extension WelcomeOption.ID {

    /// Whether to add the starter projects once the user taps Get Started.
    static let addSamples: Self = "addSamples"
}

/// Defines the example's four-page welcome flow and its visual appearance.
@MainActor
enum ExampleWelcome {

    // MARK: - Appearance

    /// Creates the example's dark appearance, using base fonts that WelcomeKit scales for Dynamic Type.
    static func appearance() -> WelcomeAppearance {
        var appearance = WelcomeAppearance()

        // Inherit the host's tint and apply the welcome pages' palette.
        appearance.backgroundColor = ExampleTheme.background
        appearance.secondaryBackgroundColor = ExampleTheme.card
        appearance.titleColor = .label
        appearance.bodyColor = ExampleTheme.secondary
        appearance.captionColor = ExampleTheme.quiet
        appearance.buttonTextColor = .white

        // Supply unscaled fonts so the library can adapt to the current text size.
        appearance.titleFont = .systemFont(ofSize: 34, weight: .bold)
        appearance.bodyFont = .systemFont(ofSize: 17)
        appearance.captionFont = .systemFont(ofSize: 13)

        // Keep lines of text to a comfortable reading length on wide screens.
        appearance.maximumContentWidth = 520
        return appearance
    }

    // MARK: - Page Definitions

    /// Creates a fresh set of pages with an initially unchecked sample choice.
    /// Option identifiers also serve as the host's keys when reading the final answers.
    static func pages() -> [WelcomePage] {
        [
            // The first page receives the flow's one-time entrance animation, and uses
            // larger type than the rest of the flow to make a stronger first impression.
            WelcomePage(
                id: "welcome",
                title: heroTitle("Welcome to\nWelcomeKit", accenting: "WelcomeKit"),
                body: heroBody("A thoughtful first hello for your app. Explore a few features, then make yourself at home."),
                media: WelcomeMedia { AppIconMediaView() },
                // Wrap the body to roughly the heading's width on wide screens, rather than the full column.
                maximumBodyWidth: 460
            ),

            // Introduce features with a built-in grid, whose cards zoom in the first time the page settles.
            WelcomePage(
                id: "features",
                title: "Make room for your ideas",
                body: emphasized(
                    "Gather your thoughts, explore something new, and turn inspiration into your next project. Make it your own, one idea at a time.",
                    phrase: "Make it your own"
                ),
                media: .grid([
                    WelcomeMediaItem(title: "Organize", subtitle: "Find your focus", systemImage: "square.grid.2x2"),
                    WelcomeMediaItem(title: "Create", subtitle: "Try a fresh idea", systemImage: "pencil.and.outline"),
                    WelcomeMediaItem(title: "Explore", subtitle: "Discover more", systemImage: "safari"),
                    WelcomeMediaItem(title: "Share", subtitle: "Make it a team effort", systemImage: "person.2")
                ])
            ),

            // Show illustrative content sources in a list, whose rows grow in one after another,
            // and lead into the optional starter projects. The first two rows are the built-in
            // item content; the last is the example's own link preview, in a card of its own color.
            WelcomePage(
                id: "content",
                title: "Bring everything together",
                body: "Your ideas can start anywhere. Keep useful files, favorite photos, and interesting links close at hand.",
                caption: "These sources illustrate an onboarding page. This example doesn’t import your content.",
                media: WelcomeMedia(styledBy: { appearance in
                    let files = WelcomeMediaItem(title: "Files", subtitle: "iCloud Drive and your file providers",
                                                 systemImage: "folder.fill", tintColor: .systemBlue)
                    let photos = WelcomeMediaItem(title: "Photos", subtitle: "Images that capture your ideas",
                                                  systemImage: "photo.fill", tintColor: .systemIndigo)
                    return WelcomeListView(cells: [
                        WelcomeCell(content: WelcomeListItemView(item: files, appearance: appearance)),
                        WelcomeCell(content: WelcomeListItemView(item: photos, appearance: appearance)),
                        WelcomeCell(content: LinkRowView(),
                                    style: WelcomeCellStyle(backgroundColor: UIColor.systemGreen.withAlphaComponent(0.16),
                                                            cornerRadius: 22))
                    ], appearance: appearance)
                })
            ),

            // Keep the sample choice pending until the user taps Get Started.
            WelcomePage(
                id: "samples",
                title: "Start with a little inspiration",
                body: "Explore three starter projects, or begin with a blank slate. The choice is yours.",
                caption: "These are local demo projects. No files are downloaded in this example.",
                media: WelcomeMedia { SampleCardsView() },
                options: [WelcomeOption(
                    id: .addSamples,
                    title: "Add starter projects",
                    initiallySelected: false
                )]
            )
        ]
    }

    // MARK: - Content Helpers

    /// Sets the first page's heading in large, tightly spaced type, with a phrase such as
    /// the app's name in the accent color.
    /// - Parameters:
    ///   - text: The complete heading, using `\n` to separate its lines.
    ///   - phrase: The portion of the heading to draw in the accent color.
    private static func heroTitle(_ text: String, accenting phrase: String) -> WelcomeText {
        // A line-height multiple, unlike a fixed line height, keeps scaling with Dynamic Type.
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 0.9

        // Set the whole heading in large bold type, then tint just the accented phrase.
        let attributed = NSMutableAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 45, weight: .bold),
            .paragraphStyle: paragraph
        ])
        attributed.addAttribute(.foregroundColor, value: ExampleTheme.accent,
                                range: (text as NSString).range(of: phrase))
        return .attributed(attributed)
    }

    /// Sets the first page's body in larger, more openly spaced type than the rest of the flow.
    /// - Parameter text: The body text to display.
    private static func heroBody(_ text: String) -> WelcomeText {
        // Open up the line spacing proportionally, so it still scales with Dynamic Type.
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.13

        // Apply the larger body font and spacing to the whole text.
        return .attributed(NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 20),
            .paragraphStyle: paragraph
        ]))
    }

    /// Highlights a phrase while leaving the remaining text styled by the welcome appearance.
    /// - Parameters:
    ///   - text: The complete body text to display.
    ///   - phrase: The portion of the text to draw in semibold type, in the heading's color.
    private static func emphasized(_ text: String, phrase: String) -> WelcomeText {
        let attributed = NSMutableAttributedString(string: text)
        attributed.addAttributes([
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold),
            .foregroundColor: UIColor.label
        ], range: (text as NSString).range(of: phrase))
        return .attributed(attributed)
    }
}
