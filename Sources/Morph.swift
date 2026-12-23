import SwiftUI

/// The compact side bar: a drop on the screen edge (open = 0) that flows into the whole panel (open = 1).
struct Morph: Shape {
    var open: CGFloat
    var swell: CGFloat   // grows a little when the pointer comes near
    var target: CGSize?  // what it flows into; nil: the whole panel
    var bend: CGFloat = 0 // how far up (-) or down (+) the drop leans after the pointer

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(open, swell), bend) }
        set { open = newValue.first.first; swell = newValue.first.second; bend = newValue.second }
    }

    static let maxBend: CGFloat = 55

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
        // Like water drawn to the pointer: the tip goes all the way. On the edge the side towards the pointer
        // slides nearly as far, so its shoulder keeps its curve; the other side lags and is drawn out behind.
        // The nose reaches a little further the more it leans.
        let upper = bend * (bend < 0 ? 0.85 : 0.15), lower = bend * (bend > 0 ? 0.85 : 0.15), reach = 7 * min(1, abs(bend) / Self.maxBend)
        // Each pair: where the point is in the drop, and where it is in the finished panel.
        func p(_ dx: CGFloat, _ dy: CGFloat, _ px: CGFloat, _ py: CGFloat) -> CGPoint {
            let foot = dy < 0 ? upper : lower
            let lean = dy == 0 ? bend : foot + (bend - foot) * min(1, dx * dx * 1.6)
            return CGPoint(x: r.minX + mix(dx * (w + reach), px, square), y: mix(mid + dy * h + lean, py, square))
        }
        // A small card stays joined to the edge with soft shoulders, like the drop it was.
        let flare: CGFloat = target == nil ? 0 : 22
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: top - flare * square + upper * (1 - square)))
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
        path.addCurve(to: CGPoint(x: r.minX, y: bottom + flare * square + lower * (1 - square)),
                      control1: p(0.2, 0.3, flare, bottom), control2: p(0, 0.36, 0, bottom))
        path.closeSubpath()
        return path
    }
}
