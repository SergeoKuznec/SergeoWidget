import SwiftUI

/// The compact side bar: a drop on the screen edge (open = 0) that flows into the whole panel (open = 1).
struct Morph: Shape {
    var open: CGFloat
    var swell: CGFloat   // grows a little when the pointer comes near
    var target: CGSize?  // what it flows into; nil: the whole panel

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(open, swell) }
        set { open = newValue.first; swell = newValue.second }
    }

    static func size(swell: CGFloat) -> CGSize { CGSize(width: 18 + 13 * swell, height: 110 + 30 * swell) }

    func path(in r: CGRect) -> Path {
        func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
        let drop = Self.size(swell: swell)
        // It reaches out first, then spreads up and down, then the round nose squares off.
        let w = mix(drop.width, target?.width ?? r.width, smooth(0, 0.8, open))
        let h = mix(drop.height, target?.height ?? r.height, smooth(0.1, 0.9, open))
        let square = smooth(0.3, 1, open)
        let top = r.midY - h / 2, bottom = r.midY + h / 2, mid = r.midY
        let corner: CGFloat = 18
        // Each pair: where the point is in the drop, and where it is in the finished panel.
        func p(_ dx: CGFloat, _ dy: CGFloat, _ px: CGFloat, _ py: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + mix(dx * w, px, square), y: mix(mid + dy * h, py, square))
        }
        // A small card stays joined to the edge with soft shoulders, like the drop it was.
        let flare: CGFloat = target == nil ? 0 : 22
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: top - flare * square))
        // Upper shoulder: from the edge to the nose (in the panel: the top side and its corner).
        path.addCurve(to: p(0.55, -0.22, w - corner, top),
                      control1: p(0, -0.36, 0, top), control2: p(0.2, -0.3, flare, top))
        path.addCurve(to: p(1, 0, w, top + corner),
                      control1: p(0.85, -0.16, w - corner * 0.45, top), control2: p(1, -0.1, w, top + corner * 0.45))
        // Nose (in the panel: the right side).
        path.addCurve(to: p(1, 0, w, bottom - corner),
                      control1: p(1, 0, w, mid - h / 6), control2: p(1, 0, w, mid + h / 6))
        path.addCurve(to: p(0.55, 0.22, w - corner, bottom),
                      control1: p(1, 0.1, w, bottom - corner * 0.45), control2: p(0.85, 0.16, w - corner * 0.45, bottom))
        path.addCurve(to: CGPoint(x: r.minX, y: bottom + flare * square),
                      control1: p(0.2, 0.3, flare, bottom), control2: p(0, 0.36, 0, bottom))
        path.closeSubpath()
        return path
    }
}
