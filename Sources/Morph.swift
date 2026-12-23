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

    static let maxBend: CGFloat = 28
    var center: CGFloat = 0   // where it sits, below the middle of the edge
    var brow = false      // closed, it is a thin flat tab with soft shoulders, like SergeoStat's bar, not a drop

    static func size(swell: CGFloat) -> CGSize { CGSize(width: 18 + 13 * swell, height: 110 + 30 * swell) }

    func path(in r: CGRect) -> Path {
        func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
        let drop = Self.size(swell: swell)
        // It reaches out first, then spreads up and down, then the round nose squares off.
        let w = mix(drop.width, target?.width ?? r.width, smooth(0, 0.8, open))
        let h = mix(drop.height, target?.height ?? r.height, smooth(0.1, 0.9, open))
        let square = smooth(0.3, 1, open)
        // The panel takes the whole edge wherever the drop was; a card stays where the drop is.
        let mid = r.midY + (target == nil ? center * (1 - smooth(0, 0.6, open)) : center)
        let top = mid - h / 2, bottom = mid + h / 2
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
        // The brow: the same points, placed for a tab of this thickness. In points, not in shares of the size.
        let thick = brow ? mix(18 + 5 * swell, target?.width ?? r.width, smooth(0, 0.8, open)) : 0
        let flare0: CGFloat = 12, round: CGFloat = 8, half = h / 2
        func q(_ drop: (CGFloat, CGFloat), _ tab: (CGFloat, CGFloat), _ px: CGFloat, _ py: CGFloat) -> CGPoint {
            guard brow else { return p(drop.0, drop.1, px, py) }
            return CGPoint(x: r.minX + mix(tab.0, px, square), y: mix(mid + tab.1, py, square))
        }
        // A small card stays joined to the edge with soft shoulders, like the drop it was.
        let flare: CGFloat = target == nil ? 0 : 22
        let start = brow ? mid - half - flare0 : top + upper, end = brow ? mid + half + flare0 : bottom + lower
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: mix(start, top - flare, square)))
        // Upper shoulder: from the edge to the nose (in the panel: the top side and its corner).
        path.addCurve(to: q((0.55, -0.22), (flare0, -half), w - corner, top),
                      control1: q((0, -0.36), (0, -half - flare0 * 0.45), 0, top),
                      control2: q((0.2, -0.3), (flare0 * 0.45, -half), flare, top))
        path.addCurve(to: q((1, 0), (thick, -half + round), w, top + corner),
                      control1: q((0.85, -0.16), (thick - round * 0.45, -half), w - corner * 0.45, top),
                      control2: q((1, -0.1), (thick, -half + round * 0.45), w, top + corner * 0.45))
        // Nose (in the panel: the right side).
        path.addCurve(to: q((1, 0), (thick, half - round), w, bottom - corner),
                      control1: q((1, 0), (thick, -half / 3), w, mid - h / 6),
                      control2: q((1, 0), (thick, half / 3), w, mid + h / 6))
        path.addCurve(to: q((0.55, 0.22), (flare0, half), w - corner, bottom),
                      control1: q((1, 0.1), (thick, half - round * 0.45), w, bottom - corner * 0.45),
                      control2: q((0.85, 0.16), (thick - round * 0.45, half), w - corner * 0.45, bottom))
        path.addCurve(to: CGPoint(x: r.minX, y: mix(end, bottom + flare, square)),
                      control1: q((0.2, 0.3), (flare0 * 0.45, half), flare, bottom),
                      control2: q((0, 0.36), (0, half + flare0 * 0.45), 0, bottom))
        path.closeSubpath()
        return path
    }
}
