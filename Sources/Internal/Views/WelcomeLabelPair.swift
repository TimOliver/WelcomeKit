//
//  WelcomeLabelPair.swift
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

/// A title and optional detail shared by grid cards, list items and switches. Both
/// labels stay direct children of their owner, which supplies a single VoiceOver stop.
@MainActor
internal struct WelcomeLabelPair {
    let title = UILabel()
    let detail = UILabel()
    private let spacing: CGFloat

    /// Configures two wrapping labels. Option rows supply their own scaled fonts.
    init(title: String, detail: String?, appearance: WelcomeAppearance, spacing: CGFloat) {
        self.spacing = spacing
        self.title.text = title
        self.title.textColor = appearance.titleColor
        self.detail.text = detail
        self.detail.textColor = appearance.bodyColor
        self.detail.isHidden = detail == nil

        for label in [self.title, self.detail] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
    }

    /// Grid cards and list rows share a headline and differ in their subtitle style.
    init(item: WelcomeMediaItem, appearance: WelcomeAppearance, subtitleStyle: UIFont.TextStyle) {
        self.init(title: item.title, detail: item.subtitle, appearance: appearance, spacing: 3)
        title.font = .preferredFont(forTextStyle: .headline)
        detail.font = .preferredFont(forTextStyle: subtitleStyle)
    }

    /// The combined height of both labels at the available width, including any gap.
    func height(forWidth width: CGFloat) -> CGFloat {
        heights(forWidth: width).total
    }

    /// Places both labels in an already mirrored column. Grid titles align at the top
    /// even when a taller neighbor determines the row height. Other rows center their text.
    func layout(in column: CGRect, centered: Bool = true) {
        let sizes = heights(forWidth: column.width)
        let top = centered ? column.midY - sizes.total / 2 : column.minY
        title.frame = CGRect(x: column.minX, y: top, width: column.width, height: sizes.title)
        detail.frame = CGRect(x: column.minX, y: top + sizes.total - sizes.detail,
                              width: column.width, height: sizes.detail)
    }

    /// Omitting the detail removes both its height and its spacing. Measurements before
    /// the parent has a width must still leave room for the parent's minimum touch target.
    private func heights(forWidth width: CGFloat) -> (title: CGFloat, detail: CGFloat, total: CGFloat) {
        guard width > 0 else { return (0, 0, 0) }
        let size = CGSize(width: width, height: .greatestFiniteMagnitude)
        let first = ceil(title.sizeThatFits(size).height)
        guard !detail.isHidden else { return (first, 0, first) }
        let second = ceil(detail.sizeThatFits(size).height)
        return (first, second, first + spacing + second)
    }
}
