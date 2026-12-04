import SwiftUI
import AppKit

struct MenuBarLabelView: View {
    @ObservedObject var store: PRStore

    var body: some View {
        if let badge = badgeInfo {
            Image(nsImage: makeCombinedMenuBarImage(
                symbolName: iconName,
                count: badge.count,
                badgeColor: badge.color
            ))
        } else {
            Image(systemName: iconName)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private var iconName: String {
        if store.isPausedBySchedule {
            return "moon.zzz"
        }
        if store.errorMessage != nil {
            return "exclamationmark.triangle"
        }
        if store.hasUrgentPRs {
            return "flame.fill"
        }
        if store.actionableCount > 0 || !store.otherTeamPRs.isEmpty {
            return "arrow.triangle.pull"
        }
        return "checkmark.circle"
    }

    private var badgeInfo: (count: Int, color: NSColor)? {
        if store.isPausedBySchedule || store.errorMessage != nil {
            return nil
        }
        if !store.missingOneApprovalPRs.isEmpty {
            return (store.actionableCount, .systemRed)
        }
        if !store.needsYourReviewPRs.isEmpty {
            return (store.actionableCount, .systemOrange)
        }
        if !store.otherTeamPRs.isEmpty {
            return (store.otherTeamPRs.count, .systemBlue)
        }
        return nil
    }

    /// Renders icon + colored numbered pill into a SINGLE NSImage so macOS MenuBarExtra
    /// displays both and preserves badge color.
    private func makeCombinedMenuBarImage(
        symbolName: String,
        count: Int,
        badgeColor: NSColor
    ) -> NSImage {
        let text = count > 99 ? "99+" : "\(count)"
        let font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: textAttrs)

        let iconConfig = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.labelColor]))
        let symbolImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(iconConfig)
        let symbolSize = symbolImage?.size ?? NSSize(width: 14, height: 14)

        let spacing: CGFloat = 4
        let badgeHeight: CGFloat = 15
        let hPadding: CGFloat = text.count == 1 ? 0 : 4.5
        let badgeWidth = max(badgeHeight, ceil(textSize.width) + hPadding * 2)

        let totalHeight: CGFloat = 18
        let totalWidth = ceil(symbolSize.width) + spacing + badgeWidth
        let canvasSize = NSSize(width: totalWidth, height: totalHeight)

        let image = NSImage(size: canvasSize, flipped: false) { rect in
            // 1. Draw SF Symbol icon on the left
            if let symbolImage {
                let iconRect = NSRect(
                    x: 0,
                    y: (rect.height - symbolSize.height) / 2,
                    width: symbolSize.width,
                    height: symbolSize.height
                )
                symbolImage.draw(in: iconRect)
            }

            // 2. Draw colored badge pill on the right
            let badgeRect = NSRect(
                x: ceil(symbolSize.width) + spacing,
                y: (rect.height - badgeHeight) / 2,
                width: badgeWidth,
                height: badgeHeight
            )
            let pillPath = NSBezierPath(
                roundedRect: badgeRect,
                xRadius: badgeHeight / 2,
                yRadius: badgeHeight / 2
            )
            badgeColor.setFill()
            pillPath.fill()

            // 3. Draw white count centered inside the pill
            let textRect = NSRect(
                x: badgeRect.origin.x + (badgeRect.width - textSize.width) / 2,
                y: badgeRect.origin.y + (badgeRect.height - textSize.height) / 2 - 0.5,
                width: textSize.width,
                height: textSize.height
            )
            (text as NSString).draw(in: textRect, withAttributes: textAttrs)
            return true
        }
        image.isTemplate = false
        return image
    }
}
