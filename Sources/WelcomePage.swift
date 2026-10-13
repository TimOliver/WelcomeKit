//
//  WelcomePage.swift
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

/// A configured page with an identity independent of its position in the welcome flow.
@MainActor
public struct WelcomePage {

    // MARK: - Page Templates

    /// The presentation and interaction offered by a page.
    public enum Template {

        /// Introductory content with an entrance animation that can play once per flow.
        case welcome(WelcomeContent)

        /// Informational content with no option controls or welcome entrance animation.
        case information(WelcomeContent)

        /// Content followed by independently selectable checkbox options.
        case options(WelcomeOptions)
    }

    // MARK: - Public Properties

    /// The page's stable identity. Must be nonempty and unique within the flow.
    public let id: String

    /// The page's content and presentation style.
    public let template: Template

    // MARK: - Creation

    /// Creates a page configuration to include in a welcome controller.
    /// IDs are validated when the controller is created.
    /// - Parameters:
    ///   - id: A nonempty ID that is unique within the flow.
    ///   - template: The content and presentation style to use for this page.
    public init(id: String, template: Template) {
        self.id = id
        self.template = template
    }

    // MARK: - Content Access

    /// The media and text shared by every template, independent of its option controls.
    var content: WelcomeContent {
        switch template {
        case .welcome(let content), .information(let content):
            return content
        case .options(let options):
            return options.content
        }
    }

    /// The checkbox options for this page, or an empty array for other templates.
    var options: [WelcomeOption] {
        if case .options(let options) = template {
            return options.choices
        }
        return []
    }

    /// Whether the page is eligible for the welcome entrance animation.
    var isWelcome: Bool {
        if case .welcome = template {
            return true
        }
        return false
    }
}

/// Page text that uses the flow's appearance or supplies its own inline attributes for emphasis.
public enum WelcomeText: ExpressibleByStringLiteral {

    /// Unstyled text that inherits the relevant font and color from the appearance.
    case plain(String)

    /// Styled text whose font attributes are scaled from their original sizes for Dynamic Type.
    case attributed(NSAttributedString)

    // MARK: - Creation

    /// Creates plain text from a string literal.
    /// - Parameter value: The text to display using the flow's appearance.
    public init(stringLiteral value: String) {
        self = .plain(value)
    }
}

/// The heading, supporting text, and optional media displayed by any page template.
@MainActor
public struct WelcomeContent {

    // MARK: - Public Properties

    /// The page heading, also exposed as an accessibility header.
    public let title: String

    /// Optional body text displayed below the heading.
    public let body: WelcomeText?

    /// Optional supporting text displayed below the body in the caption style.
    public let caption: WelcomeText?

    /// Optional custom media displayed above the page's text.
    public let media: WelcomeMedia?

    // MARK: - Creation

    /// Creates the content shared by a page's template.
    /// - Parameters:
    ///   - title: The page heading.
    ///   - body: Supporting body text. Defaults to `nil`, omitting the body label.
    ///   - caption: Additional caption text. Defaults to `nil`, omitting the caption label.
    ///   - media: A configuration for custom media above the text. Defaults to `nil`.
    public init(title: String,
                body: WelcomeText? = nil,
                caption: WelcomeText? = nil,
                media: WelcomeMedia? = nil) {
        self.title = title
        self.body = body
        self.caption = caption
        self.media = media
    }
}

/// A checkbox option whose selection is kept in memory until the welcome flow finishes.
/// The host decides how to apply completed answers; the option does not perform actions itself.
public struct WelcomeOption {

    // MARK: - Public Properties

    /// The option's stable identity. Must be nonempty and unique within its page.
    public let id: String

    /// The main label displayed beside the checkbox.
    public let title: String

    /// Optional supporting text displayed below the option's title.
    public let detail: String?

    /// The selection used when a new flow is created.
    /// Returning to a page within that flow preserves the user's current selection.
    public let initiallySelected: Bool

    // MARK: - Creation

    /// Creates an independently selectable option for an options page.
    /// - Parameters:
    ///   - id: A nonempty ID that is unique within the containing page.
    ///   - title: The option's main label.
    ///   - detail: Supporting text below the label. Defaults to `nil`.
    ///   - initiallySelected: Whether the option starts checked in a new flow. Defaults to `false`.
    public init(id: String, title: String, detail: String? = nil, initiallySelected: Bool = false) {
        self.id = id
        self.title = title
        self.detail = detail
        self.initiallySelected = initiallySelected
    }
}

/// Page content followed by an ordered list of independently selectable checkbox options.
@MainActor
public struct WelcomeOptions {

    // MARK: - Public Properties

    /// The heading, supporting text, and media displayed above the options.
    public let content: WelcomeContent

    /// The options to display in order. Option IDs must be unique within this page.
    public let choices: [WelcomeOption]

    // MARK: - Creation

    /// Creates the content and choices for an options page.
    /// - Parameters:
    ///   - content: The page content to display before the options.
    ///   - choices: The checkbox options in display order. May be empty.
    public init(content: WelcomeContent, choices: [WelcomeOption]) {
        self.content = content
        self.choices = choices
    }
}
