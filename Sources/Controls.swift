import SwiftUI

// Pieces shared by the two forms that slide out of the panel.

let fieldFill = Color.primary.opacity(0.08)

/// Dark rounded background every form sits on.
struct FormBackground: ViewModifier {
    let width: CGFloat
    @Environment(\.cardResized) private var resized

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(width: width)
            .background(PanelBackground(color: .current))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.10)))
            .foregroundStyle(PanelColor.current.text)
            .environment(\.colorScheme, PanelColor.current.scheme)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resized($0) }
    }
}

struct FormHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        HStack {
            Text(title).font(.system(size: 16, weight: .semibold))
            Spacer()
            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).opacity(0.7)
                .frame(width: 24, height: 24).background(Circle().fill(Color.primary.opacity(0.1)))
                .contentShape(Circle()).onTapGesture(perform: close)
        }
    }
}

struct FormButton: View {
    let text: String
    let fill: Color
    let ink: Color
    let action: () -> Void

    var body: some View {
        Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(ink)
            .padding(.horizontal, 18).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(fill))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }
}

/// Month grid that picks a day and keeps the time already chosen.
struct MiniMonth: View {
    @Binding var date: Date
    @Binding var month: Date
    let accent: Color

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        return c
    }

    var body: some View {
        let first = cal.dateInterval(of: .month, for: month)!.start
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -lead, to: first)!
        let days = (0..<42).map { cal.date(byAdding: .day, value: $0, to: start)! }
        return VStack(spacing: 5) {
            HStack {
                Text(fmt(first, "LLLL yyyy")).font(.system(size: 14, weight: .semibold))
                Spacer()
                arrow("chevron.left", -1)
                arrow("chevron.right", 1)
            }
            LazyVGridCompat(columns: 7, items: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"].map {
                AnyView(Text($0).font(.system(size: 10, weight: .medium)).opacity(0.45)) })
            LazyVGridCompat(columns: 7, items: days.map { day in
                let selected = cal.isDate(day, inSameDayAs: date)
                let today = cal.isDateInToday(day)
                return AnyView(Text("\(cal.component(.day, from: day))")
                    .font(.system(size: 12, weight: selected || today ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(selected ? Color.black : today ? accent : Color.primary)
                    .frame(width: 26, height: 22)
                    .background(RoundedRectangle(cornerRadius: 7).fill(selected ? accent : .clear))
                    .opacity(cal.isDate(day, equalTo: first, toGranularity: .month) ? 1 : 0.28)
                    .contentShape(Rectangle())
                    .onTapGesture { pick(day) })
            })
        }
    }

    private func pick(_ day: Date) {
        let time = cal.dateComponents([.hour, .minute], from: date)
        date = cal.date(bySettingHour: time.hour!, minute: time.minute!, second: 0, of: day) ?? day
        month = day
    }

    private func arrow(_ icon: String, _ step: Int) -> some View {
        Image(systemName: icon).font(.system(size: 12, weight: .semibold))
            .frame(width: 26, height: 20).contentShape(Rectangle())
            .onTapGesture { month = cal.date(byAdding: .month, value: step, to: month)! }
    }
}

/// "HH : MM": click a box and type the digits, or use the arrows.
struct TimeStepper: View {
    @Binding var date: Date
    @FocusState private var focus: Calendar.Component?
    @State private var typed = ""   // digits typed into the focused box

    var body: some View {
        HStack(spacing: 4) {
            part(.hour, step: 1, limit: 23)
            Text(":").font(.system(size: 14, weight: .bold))
            part(.minute, step: 5, limit: 59)
        }
        .onChange(of: focus) { typed = "" }
    }

    private func set(_ unit: Calendar.Component, _ value: Int) {
        let cal = Calendar.current
        let h = unit == .hour ? value : cal.component(.hour, from: date)
        let m = unit == .minute ? value : cal.component(.minute, from: date)
        date = cal.date(bySettingHour: h, minute: m, second: 0, of: date) ?? date
    }

    private func part(_ unit: Calendar.Component, step: Int, limit: Int) -> some View {
        let value = Calendar.current.component(unit, from: date)
        let editing = focus == unit
        let text = Binding<String>(
            // A focused empty box shows the old value as a grey hint, ready to be typed over.
            get: { editing ? typed : String(format: "%02d", value) },
            set: { new in
                guard editing else { return }
                // A third digit starts the number again.
                var digits = new.filter { $0.isASCII && $0.isNumber }
                if digits.count > 2 { digits = String(digits.suffix(1)) }
                if let n = Int(digits), n > limit { digits = String(digits.suffix(1)) }
                typed = digits
                guard let n = Int(digits) else { return }
                set(unit, n)
                // The hour is complete: go on to the minutes.
                if unit == .hour && (digits.count == 2 || n > 2) { focus = .minute }
            })
        return HStack(spacing: 3) {
            TextField(String(format: "%02d", value), text: text)
                .textFieldStyle(.plain)
                .focused($focus, equals: unit)
                .multilineTextAlignment(.center)
                .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .frame(width: 24)
            VStack(spacing: 0) {
                Image(systemName: "chevron.up").frame(width: 18, height: 13).contentShape(Rectangle())
                    .onTapGesture { focus = nil; set(unit, (value + step) % (limit + 1)) }
                Image(systemName: "chevron.down").frame(width: 18, height: 13).contentShape(Rectangle())
                    .onTapGesture { focus = nil; set(unit, (value - step + limit + 1) % (limit + 1)) }
            }
            .font(.system(size: 9, weight: .bold)).opacity(0.7)
        }
        .padding(.leading, 8).padding(.trailing, 3).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 9).fill(fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(editing ? 0.5 : 0), lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture { focus = unit }
    }
}

private struct CardResized: EnvironmentKey {
    static let defaultValue: (CGFloat) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Tells the window of a form that the form grew or shrank.
    var cardResized: (CGFloat) -> Void {
        get { self[CardResized.self] }
        set { self[CardResized.self] = newValue }
    }
}
