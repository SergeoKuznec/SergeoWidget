import SwiftUI

/// The reminder that slides out of the panel: what, when, and a bar counting down until it hides.
struct AlertCard: View {
    static let seconds = 5.0

    let event: Event
    let width: CGFloat
    let accent: Color
    var countdownDone = false   // a countdown reached zero, not a calendar reminder
    var bare = false            // no card of its own: the drop around it is the card
    var delay = EditorPanel.openTime
    var close: () -> Void = {}

    @State private var progress = 0.0
    @State private var left = Int(seconds)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: countdownDone ? "hourglass.bottomhalf.filled" : "bell.fill").foregroundStyle(accent)
                Text(when).font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
                Spacer()
                Text("\(left)").font(.system(size: 12, weight: .bold)).monospacedDigit().opacity(0.6)
            }
            HStack(alignment: .top, spacing: 9) {
                RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: event.color)).frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title).font(.system(size: 16, weight: .semibold)).lineLimit(3)
                    if let place = event.location, !place.isEmpty {
                        Text(place.replacingOccurrences(of: "\n", with: ", ")).font(.system(size: 12)).opacity(0.6).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule().fill(accent).frame(width: g.size.width * progress)
                    Circle().fill(accent).overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                        .frame(width: 9, height: 9).offset(x: (g.size.width - 9) * progress)
                }
            }
            .frame(height: 5)
        }
        .padding(16)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color(red: 0.09, green: 0.10, blue: 0.13).opacity(bare ? 0 : 0.97)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(accent.opacity(bare ? 0 : 0.5)))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
        .task {
            // The bar starts once the card has slid out.
            try? await Task.sleep(for: .seconds(delay))
            withAnimation(.linear(duration: Self.seconds)) { progress = 1 }
            while left > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                left -= 1
            }
        }
    }

    private var when: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        let today = Calendar.current.isDateInToday(event.start)
        f.dateFormat = event.allDay ? "d MMM" : today ? "HH:mm" : "d MMM, HH:mm"
        let at = event.allDay && today ? "Today" : f.string(from: event.start)
        if countdownDone { return "Countdown finished · \(at)" }
        let minutes = Int((event.start.timeIntervalSinceNow / 60).rounded())
        if event.allDay || minutes >= 24 * 60 { return at }
        if minutes <= 0 { return "\(at) · now" }
        return minutes < 60 ? "\(at) · in \(minutes) min" : "\(at) · in \(minutes / 60) h \(minutes % 60) min"
    }
}
