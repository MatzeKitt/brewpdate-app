import AppKit

/// The menu bar icon: an empty mug, or a full one with translucent update arrows in it, which turn
/// while updates are installed.
///
/// Drawn rather than an SF Symbol of its own, as there is none for a mug with arrows. The arrows are
/// drawn too: those of `arrow.trianglehead.2.clockwise` are taller than wide, so they'd wobble as
/// they turn.
///
/// Both states are drawn images, even the empty mug, which could be the symbol itself: the menu bar
/// places a symbol image differently from a drawn one, which made the icon jump when it filled up.
@MainActor
enum MenuBarIcon {
    static let empty = draw(hasUpdates: false)
    static let updates = updating[0]

    /// The full mug with its arrows turned a little further in each frame, by half a turn in all:
    /// after that the two arrows look the same as at the start.
    static let updating = (0..<frameCount).map { draw(hasUpdates: true, rotation: 180 * CGFloat($0) / CGFloat(frameCount)) }

    /// How long each frame of `updating` shows, for a half turn in about a second.
    static let frameDuration = Duration.milliseconds(80)

    private static let frameCount = 12

    private static func draw(hasUpdates: Bool, rotation: CGFloat = 0) -> NSImage {
        let pointSize = NSFont.menuBarFont(ofSize: 0).pointSize
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        let mug = NSImage(systemSymbolName: hasUpdates ? "mug.fill" : "mug", accessibilityDescription: nil)!
            .withSymbolConfiguration(configuration)!

        let image = NSImage(size: mug.size, flipped: false) { rect in
            mug.draw(in: rect)
            guard hasUpdates else { return true }
            // The middle of the mug's body, measured on the symbol: the handle takes the right
            // third, the rim the top quarter.
            let center = CGPoint(x: rect.width * 0.43, y: rect.height * 0.44)
            let arrows = arrows(diameter: rect.width * 0.46, rotation: rotation)
            // Cut out, but not all the way: the arrows keep a quarter of the mug's opacity, so they
            // show as translucent in whatever color the menu bar gives the template.
            arrows.draw(
                in: CGRect(
                    x: center.x - arrows.size.width / 2,
                    y: center.y - arrows.size.height / 2,
                    width: arrows.size.width,
                    height: arrows.size.height
                ),
                from: .zero,
                operation: .destinationOut,
                fraction: 0.75
            )
            return true
        }
        // The symbol's, which the menu bar aligns the icon by, for both states alike.
        image.alignmentRect = mug.alignmentRect
        image.isTemplate = true
        return image
    }

    /// Two arrows chasing each other clockwise around a circle, turned clockwise by `rotation`
    /// degrees.
    ///
    /// Drawn opaque, so that the arrowheads and the arcs they sit on cut the mug out evenly where
    /// they overlap.
    private static func arrows(diameter: CGFloat, rotation: CGFloat) -> NSImage {
        NSImage(size: CGSize(width: diameter, height: diameter), flipped: false) { rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outer = diameter / 2
            let headWidth = outer * 0.72
            let headLength = outer * 0.46
            // The arcs' middle, so that the arrowheads' outer corners touch the edge.
            let radius = outer - headWidth / 2
            let arc: CGFloat = 112

            func point(at degrees: CGFloat, distance: CGFloat) -> CGPoint {
                let radians = degrees * .pi / 180
                return CGPoint(x: center.x + distance * cos(radians), y: center.y + distance * sin(radians))
            }

            let arcs = NSBezierPath()
            arcs.lineWidth = outer * 0.26
            arcs.lineCapStyle = .round
            let heads = NSBezierPath()
            for start: CGFloat in [20, 200] {
                // Where the arc ends in its arrowhead; angles count counterclockwise.
                let end = start - rotation
                arcs.move(to: point(at: end + arc, distance: radius))
                arcs.appendArc(withCenter: center, radius: radius, startAngle: end + arc, endAngle: end, clockwise: true)
                // The tip lies on the circle as well, so the arrowhead follows the arc.
                let tip = end - headLength / radius * 180 / .pi
                heads.move(to: point(at: end, distance: radius + headWidth / 2))
                heads.line(to: point(at: end, distance: radius - headWidth / 2))
                heads.line(to: point(at: tip, distance: radius))
                heads.close()
            }
            NSColor.black.set()
            arcs.stroke()
            heads.fill()
            return true
        }
    }
}
