import AppKit
import SwiftUI

/// Background of the panel, the side bar and the forms: the widget's own dark blue and SergeoStat's bar colours.
/// All are dark except white glass, which turns the text dark. The glasses are a tint over a blur of what is behind.
enum PanelColor: String, CaseIterable {
    case standard, black, graphite, navy, blue, green, burgundy, purple, glass, glassEdge, glassWhite

    static var current: PanelColor {
        UserDefaults.standard.string(forKey: "panelColor").flatMap(PanelColor.init) ?? .glass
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

    static let opacityRange = 0.1...1.0
    var defaultOpacity: Double {
        switch self {
        case .standard: 0.93
        case .glass: 0.6   // the same as SergeoStat's bar, so the two look alike side by side
        case .glassEdge, .glassWhite: 0.8
        default: 1
        }
    }

    // Each colour remembers its own setting of the slider.
    var opacityKey: String { "opacity.\(rawValue)" }
    var opacity: Double {
        let stored = UserDefaults.standard.object(forKey: opacityKey) as? Double ?? defaultOpacity
        return min(Self.opacityRange.upperBound, max(Self.opacityRange.lowerBound, stored))
    }
    /// Only the glasses are frosted. The other colours, thinned, are simply see-through.
    var blurs: Bool { isGlass }
    /// How much of the frost stays: all of it for a glass as shipped, none at all at the slider's lowest, so
    /// that what is behind shows sharp there and not as a smear.
    var density: Double {
        let low = Self.opacityRange.lowerBound
        return min(1, max(0, (opacity - low) / (defaultOpacity - low)))
    }

    var solid: Color { Color(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2, opacity: 1) }
    var tint: Color { solid.opacity(opacity) }
    /// For the flowing shapes; a blur is laid behind them separately where there is one.
    var flat: Color { tint }
    var text: Color { isLight ? Color(white: 0.08) : .white }
    var scheme: ColorScheme { isLight ? .light : .dark }
    /// Faint text on a white panel reads much weaker than on a dark one, so there it is made stronger.
    static func faded(_ opacity: Double) -> Double { current.isLight ? min(1, opacity + 0.25) : opacity }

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
    /// Any other outline, drawn at the view's full size; then the corner radii are not used.
    var outline: ((CGRect) -> Path)?
    var size = CGSize.zero
    var density = 1.0

    func makeNSView(context: Context) -> FrostView {
        let view = FrostView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.maskImage = mask()
        return view
    }

    func updateNSView(_ view: FrostView, context: Context) {
        if outline != nil { view.maskImage = mask() }
        view.isLight = light
        view.appearance = NSAppearance(named: light ? .vibrantLight : .vibrantDark)
        view.density = density
        // AppKit builds the material's layers a moment later.
        DispatchQueue.main.async { view.density = density }
    }

    private func mask() -> NSImage {
        if let outline, size.width > 0, size.height > 0 {
            return NSImage(size: size, flipped: true) { rect in
                guard let context = NSGraphicsContext.current?.cgContext else { return false }
                context.addPath(outline(rect).cgPath)
                context.setFillColor(NSColor.black.cgColor)
                context.fillPath()
                return true
            }
        }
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

/// The system's frosted glass, thinned the way SergeoStat thins it: less blur and none of the material's own
/// paint, so that only our tint dims the background. The layers are AppKit internals; if their names change,
/// the glass just stays as dense as the system draws it.
final class FrostView: NSVisualEffectView {
    var isLight = false
    // 1 is the material as AppKit draws it, 0 the clearest frost.
    var density = 1.0 { didSet { frost() } }
    private var frosted = false
    private var systemBlur: Double?

    override func updateLayer() {
        super.updateLayer()
        frost()
    }

    private func frost() {
        // A glass that was never thinned is left exactly as AppKit built it.
        guard density < 1 || frosted else { return }
        var layers = layer?.sublayers ?? []
        while let next = layers.popLast() {
            layers += next.sublayers ?? []
            switch next.name {
            case "fill", "tone":
                next.isHidden = density == 0
                next.opacity = Float(density)
                frosted = true
            case "backdrop":
                // Writing a key path through a missing filter raises an exception: look for the filter first.
                let blur = next.filters?.compactMap { $0 as? NSObject }.first { $0.value(forKey: "name") as? String == "gaussianBlur" }
                guard let blur, let radius = blur.value(forKey: "inputRadius") as? Double else { break }
                let system = systemBlur ?? radius
                systemBlur = system
                next.setValue(system * density, forKeyPath: "filters.gaussianBlur.inputRadius")
                frosted = true
            default: break
            }
        }
        // Back at full density everything is restored.
        if density >= 1 { frosted = false }
    }
}

struct PanelBackground: View {
    let color: PanelColor
    var leading: CGFloat = 22
    var trailing: CGFloat = 22
    // Read when the parent draws, so that moving the slider redraws the background.
    var opacity = PanelColor.current.opacity

    var body: some View {
        ZStack {
            if color.blurs { Blur(light: color.isLight, leading: leading, trailing: trailing, density: color.density).id(color) }
            UnevenRoundedRectangle(topLeadingRadius: leading, bottomLeadingRadius: leading,
                                   bottomTrailingRadius: trailing, topTrailingRadius: trailing)
                .fill(color.solid.opacity(opacity))
        }
    }
}
