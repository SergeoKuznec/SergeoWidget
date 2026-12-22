import AppKit
import SwiftUI

/// Background of the panel, the side bar and the forms: the widget's own dark blue and SergeoStat's bar colours.
/// All are dark except white glass, which turns the text dark. The glasses are a tint over a blur of what is behind.
enum PanelColor: String, CaseIterable {
    case standard, black, graphite, navy, blue, green, burgundy, purple, glass, glassEdge, glassWhite

    static var current: PanelColor {
        UserDefaults.standard.string(forKey: "panelColor").flatMap(PanelColor.init) ?? .standard
    }

    var title: String {
        switch self {
        case .glassEdge: "Glass edge"
        case .glassWhite: "Glass white"
        default: rawValue.capitalized
        }
    }

    var isGlass: Bool { self == .glass || self == .glassEdge || self == .glassWhite }
    var isLight: Bool { self == .glassWhite }

    private var rgb: (Double, Double, Double) {
        switch self {
        case .standard: (0.09, 0.10, 0.13)
        case .black, .glass, .glassEdge: (0, 0, 0)
        case .graphite: (0.17, 0.17, 0.18)
        case .navy: (0.05, 0.09, 0.20)
        case .blue: (0.04, 0.19, 0.37)
        case .green: (0.04, 0.21, 0.14)
        case .burgundy: (0.27, 0.05, 0.10)
        case .purple: (0.18, 0.09, 0.33)
        case .glassWhite: (1, 1, 1)
        }
    }

    private var tintOpacity: Double {
        switch self {
        case .standard: 0.93
        case .glass: 0.6
        case .glassEdge: 0.32
        case .glassWhite: 0.42
        default: 1
        }
    }

    var solid: Color { Color(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2, opacity: 1) }
    var tint: Color { solid.opacity(tintOpacity) }
    /// For shapes that cannot have a blur behind them (the flowing drop): dense enough to stay readable.
    var flat: Color { solid.opacity(isGlass ? 0.82 : tintOpacity) }
    var text: Color { isLight ? Color(white: 0.08) : .white }
    var scheme: ColorScheme { isLight ? .light : .dark }

    /// Menu sample; the glasses show see-through.
    var swatch: NSColor {
        switch self {
        case .glass: NSColor(white: 0.25, alpha: 0.65)
        case .glassEdge: NSColor(white: 0.1, alpha: 0.75)
        case .glassWhite: NSColor(white: 0.95, alpha: 0.75)
        default: NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        }
    }
}

/// Blur behind the window, cut to rounded corners: SwiftUI clipping does not reach it.
struct Blur: NSViewRepresentable {
    let light: Bool
    let leading: CGFloat
    let trailing: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.maskImage = mask()
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.appearance = NSAppearance(named: light ? .vibrantLight : .vibrantDark)
    }

    private func mask() -> NSImage {
        let side = 2 * max(leading, trailing) + 1
        let shape = UnevenRoundedRectangle(topLeadingRadius: leading, bottomLeadingRadius: leading,
                                           bottomTrailingRadius: trailing, topTrailingRadius: trailing)
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(shape.path(in: rect).cgPath)
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            return true
        }
        let inset = max(leading, trailing)
        image.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        image.resizingMode = .stretch
        return image
    }
}

struct PanelBackground: View {
    let color: PanelColor
    var leading: CGFloat = 22
    var trailing: CGFloat = 22

    var body: some View {
        ZStack {
            if color.isGlass { Blur(light: color.isLight, leading: leading, trailing: trailing).id(color) }
            UnevenRoundedRectangle(topLeadingRadius: leading, bottomLeadingRadius: leading,
                                   bottomTrailingRadius: trailing, topTrailingRadius: trailing)
                .fill(color.tint)
        }
    }
}
