import SwiftUI

/// Three thin dots at the right of an event. Holding them for a moment opens the event for editing; a line runs
/// under the event meanwhile, so a stray click does nothing and it is clear how long is left.
struct HoldToEdit: ViewModifier {
    static let time = 1.5
    let name: String    // where the form comes out of
    let color: Color
    var action: (() -> Void)?

    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            content
            if let action {
                VStack(spacing: 2.5) {
                    ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 2, height: 2) }
                }
                .opacity(progress > 0 ? 0.8 : 0.35)
                .frame(width: 16)
                .frame(maxHeight: .infinity)
                .spot(name)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: Self.time, maximumDistance: 12) {
                    progress = 0
                    action()
                } onPressingChanged: { pressing in
                    withAnimation(pressing ? .linear(duration: Self.time) : .easeOut(duration: 0.15)) {
                        progress = pressing ? 1 : 0
                    }
                }
                .help("Hold to edit")
            }
        }
        .overlay(alignment: .bottomLeading) {
            GeometryReader { g in
                Capsule().fill(color).frame(width: g.size.width * progress, height: 2)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .padding(.horizontal, 7)
            .allowsHitTesting(false)
        }
    }
}
