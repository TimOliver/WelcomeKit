//
//  ContentSourcesView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Lists three illustrative sources of content for a project.
/// Its height comes from `sizeThatFits(_:)`, which WelcomeKit measures by default.
@MainActor
final class ContentSourcesView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The informational source rows in the order presented to the user.
    private let rows = [
        ContentSourceRow(title: "Files", subtitle: "iCloud Drive and your file providers",
                        symbol: "folder.fill", color: .systemBlue),
        ContentSourceRow(title: "Photos", subtitle: "Images that capture your ideas",
                        symbol: "photo.fill", color: .systemIndigo),
        ContentSourceRow(title: "Links", subtitle: "Inspiration from around the web",
                        symbol: "link", color: .systemGreen)
    ]

    // MARK: - View Creation

    /// Creates vertically stacked source rows that grow with their text content.
    override init(frame: CGRect) {
        super.init(frame: frame)

        rows.forEach(addSubview)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Widens the rows beside the text so most descriptions fit on one line, while leaving the
    /// title room to wrap onto just two.
    var minimumWidthBesideText: CGFloat { 312 }

    /// Measures each row independently so longer descriptions can wrap naturally.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let rowSize = CGSize(width: size.width, height: .greatestFiniteMagnitude)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(rowSize).height }
        return CGSize(width: size.width, height: height + CGFloat(rows.count - 1) * 12)
    }

    /// Places the rows at their measured heights with a consistent gap between cards.
    override func layoutSubviews() {
        super.layoutSubviews()

        let rowSize = CGSize(width: bounds.width, height: .greatestFiniteMagnitude)
        var y: CGFloat = 0

        // Stack each row at its measured height, 12 points below the one before it.
        for row in rows {
            let height = row.sizeThatFits(rowSize).height
            row.frame = CGRect(x: 0, y: y, width: bounds.width, height: height)
            y += height + 12
        }
    }
}
