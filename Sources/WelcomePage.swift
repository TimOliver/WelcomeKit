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

/// A page in a welcome flow, with an identity independent of its position.
/// A page has a heading, optional body and caption text, and any number of independently
/// selectable switches. Media can appear above the text or in a column beside it.
/// Break the heading with `\n` to place its lines yourself; on the first page, each line
/// of the heading also arrives separately in the entrance animation.
@MainActor
public struct WelcomePage {

    // MARK: - Public Properties

    /// The page's stable identity. Must be nonempty and unique within the flow.
    public let id: ID

    /// The page heading, also exposed as an accessibility header.
    /// Attributed text can color part of the heading, such as the app's name.
    public var title: WelcomeText

    /// Optional body text displayed below the heading.
    public var body: WelcomeText?

    /// Optional supporting text displayed below the body in the caption style.
    public var caption: WelcomeText?

    /// Optional media displayed above or beside the page's text.
    public var media: WelcomeMedia?

    /// Switch options displayed below the text, in order. Option IDs must be unique within the flow.
    public var options: [WelcomeOption]

    /// The widest the body text may grow, in points, or `nil` to fill the page's content width.
    /// A narrower body can wrap into a shape that sits better beneath a short, large heading.
    /// The body stays at the leading edge, and narrow screens still reduce it to fit.
    public var maximumBodyWidth: CGFloat?

    /// Margins and media spacing when the page forms a single column.
    public var stackedLayout: StackedLayout

    /// Spacing for a page with media above its text, or text alone, in points.
    public struct StackedLayout: Equatable, Sendable {
        /// Space on each side, subject to the flow's maximum content width.
        public var horizontalMargin: CGFloat?
        /// Preferred space above and below the content. It may shrink to avoid scrolling.
        public var verticalMargin: CGFloat?
        /// The gap between media and the heading grows within this range as space permits.
        public var mediaSpacing: ClosedRange<CGFloat>

        /// A nil margin follows the presentation's defaults, including wider margins on large sheets.
        /// Use equal bounds for a fixed gap. Negative distances are treated as zero.
        public init(horizontalMargin: CGFloat? = nil, verticalMargin: CGFloat? = nil,
                    mediaSpacing: ClosedRange<CGFloat> = 24...32) {
            self.horizontalMargin = horizontalMargin
            self.verticalMargin = verticalMargin
            self.mediaSpacing = mediaSpacing
        }
    }

    /// Horizontal spacing when text and media sit side by side. Stacked pages ignore this.
    public var columnLayout: ColumnLayout

    /// Margins and spacing for a page with two columns, in points.
    public struct ColumnLayout: Equatable, Sendable {
        /// Space before the text column, inside the safe area.
        public var leadingMargin: CGFloat
        /// Preferred space between columns. Media that allows column balancing can use
        /// up to 16 points of this gap to bring the columns closer after text wraps.
        public var spacing: CGFloat
        /// Space after the media column, inside the safe area.
        public var trailingMargin: CGFloat

        /// The margins follow the reading direction. The default layout reserves 32 points
        /// at each edge and a preferred gap of 40 points between the columns.
        public init(leadingMargin: CGFloat = 32, spacing: CGFloat = 40, trailingMargin: CGFloat = 32) {
            self.leadingMargin = leadingMargin
            self.spacing = spacing
            self.trailingMargin = trailingMargin
        }
    }

    // MARK: - Creation

    /// Creates a page to include in a welcome controller.
    /// Page and option IDs are validated when the controller is created.
    /// - Parameters:
    ///   - id: A nonempty ID that is unique within the flow.
    ///   - title: The page heading. Use `\n` to separate its lines; in localized text, the
    ///     translator chooses the breaks so the lines read naturally in each language.
    ///   - body: Supporting body text. Defaults to `nil`, omitting the body label.
    ///   - caption: Additional caption text. Defaults to `nil`, omitting the caption label.
    ///   - media: Media displayed above or beside the text. Defaults to `nil`.
    ///   - options: Switch options displayed below the text, in order. Option IDs must be
    ///     unique across every page in the flow. Defaults to none.
    ///   - maximumBodyWidth: The widest the body text may grow, in points. Defaults to `nil`,
    ///     letting the body fill the page's content width.
    ///   - columnLayout: The margins and spacing for side-by-side layouts.
    ///   - stackedLayout: The margins and media spacing for single-column layouts.
    public init(id: ID,
                title: WelcomeText,
                body: WelcomeText? = nil,
                caption: WelcomeText? = nil,
                media: WelcomeMedia? = nil,
                options: [WelcomeOption] = [],
                maximumBodyWidth: CGFloat? = nil,
                columnLayout: ColumnLayout = .init(),
                stackedLayout: StackedLayout = .init()) {
        self.id = id
        self.title = title
        self.body = body
        self.caption = caption
        self.media = media
        self.options = options
        self.maximumBodyWidth = maximumBodyWidth
        self.columnLayout = columnLayout
        self.stackedLayout = stackedLayout
    }
}

extension WelcomePage {

    /// A page's stable identity. Declare static constants in an extension so the host
    /// refers to pages by name rather than by string:
    ///
    /// ```swift
    /// extension WelcomePage.ID {
    ///     static let privacy: Self = "privacy"
    /// }
    /// ```
    public typealias ID = WelcomeIdentifier<WelcomePage>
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

/// A switch option whose selection is kept in memory until the welcome flow finishes.
/// The host decides how to apply completed answers; the option does not perform actions itself.
public struct WelcomeOption {

    // MARK: - Public Properties

    /// The option's stable identity. Must be nonempty and unique within the flow.
    public let id: ID

    /// The main label displayed beside the switch.
    public let title: String

    /// Optional supporting text displayed below the option's title.
    public let detail: String?

    /// The selection used when a new flow is created.
    /// Returning to a page within that flow preserves the user's current selection.
    public let initiallySelected: Bool

    // MARK: - Creation

    /// Creates an independently selectable option for a page.
    /// - Parameters:
    ///   - id: A nonempty ID that is unique within the flow. Also the key for its completed answer.
    ///   - title: The option's main label.
    ///   - detail: Supporting text below the label. Defaults to `nil`.
    ///   - initiallySelected: Whether the option starts on in a new flow. Defaults to `false`.
    public init(id: ID, title: String, detail: String? = nil, initiallySelected: Bool = false) {
        self.id = id
        self.title = title
        self.detail = detail
        self.initiallySelected = initiallySelected
    }
}

extension WelcomeOption {

    /// An option's stable identity, and the key for reading its completed answer. Declare static
    /// constants in an extension so the host refers to options by name rather than by string:
    ///
    /// ```swift
    /// extension WelcomeOption.ID {
    ///     static let addSamples: Self = "addSamples"
    /// }
    /// ```
    public typealias ID = WelcomeIdentifier<WelcomeOption>
}

/// A stable, string-based identity for a page or an option. The owner keeps page and option IDs
/// distinct types, so one can't be passed where the other is expected.
public struct WelcomeIdentifier<Owner>: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral,
                                        CustomStringConvertible {

    /// The underlying string value.
    public let rawValue: String

    /// Creates an ID from its string value.
    /// - Parameter rawValue: A nonempty value that is unique within the flow.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Creates an ID from a string literal.
    /// - Parameter value: A nonempty value that is unique within the flow.
    public init(stringLiteral value: String) {
        rawValue = value
    }

    /// The underlying string value, so IDs read naturally in logs and failure messages.
    public var description: String { rawValue }
}
