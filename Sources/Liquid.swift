import SwiftUI

/// The window leaves the panel like a drop: a bulge grows on the panel's edge, stretches
/// a neck behind it, and the neck snaps as the card settles a little way off.
struct DropShape: Equatable {
    enum Side { case below, right, left }
    var side: Side
    var card: CGSize
    var gap: CGFloat
    var anchor: CGFloat   // where along the panel's edge the drop is born: opposite the button
    var mouth: CGFloat    // the button's size: the drop starts and ends that small

    /// The window: the card plus the gap back to the panel.
    var window: CGSize {
        side == .below ? CGSize(width: card.width, height: card.height + gap)
                       : CGSize(width: card.width + gap, height: card.height)
    }

    var depth: CGFloat { side == .below ? card.height : card.width }    // away from the panel
    var span: CGFloat { side == .below ? card.width : card.height }     // along its edge

    /// u = distance from the panel's edge, v = position along it.
    func rect(u: CGFloat, v: CGFloat, du: CGFloat, dv: CGFloat) -> CGRect {
        switch side {
        case .right: CGRect(x: u, y: v, width: du, height: dv)
        case .left: CGRect(x: window.width - u - du, y: v, width: du, height: dv)
        case .below: CGRect(x: v, y: u, width: dv, height: du)
        }
    }

    /// The body of the drop at a moment of the animation.
    func body(_ p: CGFloat) -> CGRect {
        let du = 24 + (depth - 24) * smooth(0, 1, p)
        let dv = mouth + (span - mouth) * smooth(0.3, 1, p)
        // Centred on the button while still attached; only then settles into its resting place.
        let v = max(0, min(anchor - dv / 2, span - dv)) * (1 - smooth(0.6, 1, p))
        // Starts hidden inside the panel and ends `gap` away from it.
        let u = -24 + 24 * smooth(0, 0.55, p) + gap * smooth(0.6, 0.95, p)
        return rect(u: u, v: v, du: du, dv: dv)
    }

    /// The bulge left on the panel's edge; it thins out so the neck can break.
    func lip(_ p: CGFloat) -> CGRect {
        let keep = 1 - smooth(0.6, 0.95, p)
        let length = (mouth + 40) * keep
        return rect(u: -40, v: anchor - length / 2, du: 40 + 7 * keep, dv: length)
    }
}

func smooth(_ from: CGFloat, _ to: CGFloat, _ x: CGFloat) -> CGFloat {
    let t = min(max((x - from) / (to - from), 0), 1)
    return t * t * (3 - 2 * t)
}

struct Liquid: ViewModifier, Animatable {
    var progress: CGFloat
    let shape: DropShape

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private var ink: Color { PanelColor.current.flat }

    func body(content: Content) -> some View {
        let p = min(max(progress, 0), 1)
        let body = shape.body(p)
        let rest = shape.body(1)
        ZStack(alignment: .topLeading) {
            // Blur, then cut at half opacity: shapes that are close flow into each other.
            Canvas { context, _ in
                context.addFilter(.alphaThreshold(min: 0.5, color: ink))
                context.addFilter(.blur(radius: 14))
                context.drawLayer { layer in
                    layer.fill(Path(roundedRect: body, cornerRadius: min(body.width, body.height) / 2 * (1 - smooth(0.3, 0.8, p)) + 22 * smooth(0.3, 0.8, p)), with: .color(.black))
                    let lip = shape.lip(p)
                    if lip.width > 1 && lip.height > 1 {
                        layer.fill(Path(roundedRect: lip, cornerRadius: min(lip.width, lip.height) / 2), with: .color(.black))
                    }
                }
            }
            .opacity(p < 0.02 ? 0 : 0.96 * (1 - smooth(0.93, 1, p)))
            .allowsHitTesting(false)

            content
                .frame(width: shape.card.width, height: shape.card.height)
                .offset(x: rest.minX, y: rest.minY)
                .mask(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 22).frame(width: body.width, height: body.height)
                        .offset(x: body.minX, y: body.minY)
                }
                .opacity(smooth(0.68, 0.96, p))
        }
        .frame(width: shape.window.width, height: shape.window.height, alignment: .topLeading)
        .clipped()
    }
}

final class DropState: ObservableObject {
    @Published var progress: CGFloat = 0
    @Published var shape: DropShape?
}

struct DropView: View {
    @ObservedObject var state: DropState
    let shape: DropShape
    let content: AnyView

    var body: some View {
        content.modifier(Liquid(progress: state.progress, shape: state.shape ?? shape))
    }
}
