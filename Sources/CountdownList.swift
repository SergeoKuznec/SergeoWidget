import SwiftUI

/// All countdowns, opened by the thin bar next to the countdown square.
struct CountdownList: View {
    @ObservedObject var model: Model
    let width: CGFloat
    let height: CGFloat   // fixed when opened, so removing a row does not resize the window
    var close: () -> Void = {}
    var add: () -> Void = {}
    var edit: (Countdown) -> Void = { _ in }

    static let rowHeight: CGFloat = 58

    private var accent: Color { Color(nsColor: model.batteryColor.nsColor) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormHeader(title: "Countdowns", close: close)
            ScrollView {
                VStack(spacing: 6) {
                    if model.countdowns.isEmpty {
                        Text("Nothing is counting down").font(.system(size: 12)).opacity(0.55).padding(.top, 8)
                    }
                    ForEach(model.sortedCountdowns) { c in row(c) }
                }
            }
            .frame(height: height)
            HStack {
                Spacer()
                FormButton(text: "+ New countdown", fill: accent, ink: .black, action: add)
            }
        }
        .modifier(FormBackground(width: width))
    }

    private func row(_ c: Countdown) -> some View {
        let done = c.date <= model.now
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(c.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                HStack {
                    Text(fmt(c.date, "d MMM yyyy, HH:mm")).opacity(0.55)
                    Spacer(minLength: 4)
                    Text(done ? "done" : c.left(model.now)).fontWeight(.semibold).foregroundStyle(done ? Color.primary.opacity(0.5) : accent)
                }
                .font(.system(size: 11)).monospacedDigit()
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.14))
                        Capsule().fill(accent).frame(width: g.size.width * c.passed(model.now))
                    }
                }
                .frame(height: 3)
            }
            .contentShape(Rectangle())
            .onTapGesture { edit(c) }
            Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).opacity(0.5)
                .frame(width: 20, height: 36).contentShape(Rectangle())
                .onTapGesture { model.remove(c.id) }
        }
        .opacity(done ? 0.6 : 1)
        .padding(.horizontal, 10)
        .frame(height: Self.rowHeight - 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(fieldFill))
    }
}
