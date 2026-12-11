import AppKit

/// The menu bar icon: an empty mug, or a full one with translucent update arrows in it.
///
/// Drawn rather than an SF Symbol of its own, as there is none for a mug with arrows. Both states
/// are drawn the same way, so they have the same size.
@MainActor
enum MenuBarIcon {
    static let empty = draw(hasUpdates: false)
    static let updates = draw(hasUpdates: true)

    private static func draw(hasUpdates: Bool) -> NSImage {
        let pointSize = NSFont.menuBarFont(ofSize: 0).pointSize
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        let mug = NSImage(systemSymbolName: hasUpdates ? "mug.fill" : "mug", accessibilityDescription: nil)!
            .withSymbolConfiguration(configuration)!
        guard hasUpdates else {
            mug.isTemplate = true
            return mug
        }
        let arrows = NSImage(systemSymbolName: "arrow.trianglehead.2.clockwise", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: pointSize * 0.42, weight: .heavy))!

        let image = NSImage(size: mug.size, flipped: false) { rect in
            mug.draw(in: rect)
            // The middle of the mug's body, measured on the symbol: the handle takes the right
            // third, the rim the top quarter.
            let center = CGPoint(x: rect.width * 0.43, y: rect.height * 0.44)
            let fit = rect.width * 0.55
            let scale = min(fit / arrows.size.width, fit / arrows.size.height)
            let size = CGSize(width: arrows.size.width * scale, height: arrows.size.height * scale)
            // Cut out, but not all the way: the arrows keep a quarter of the mug's opacity, so they
            // show as translucent in whatever color the menu bar gives the template.
            arrows.draw(
                in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height),
                from: .zero,
                operation: .destinationOut,
                fraction: 0.75
            )
            return true
        }
        image.isTemplate = true
        return image
    }
}
