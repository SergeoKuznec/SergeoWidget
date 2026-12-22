import SwiftUI

struct NewEvent {
    var title: String
    var location: String
    var calendarID: String
    var start: Date
    var end: Date
    var allDay: Bool
    var alertOffset: TimeInterval?   // seconds relative to the start
}

struct CalendarChoice: Identifiable {
    let id: String
    let title: String
    let color: NSColor
}

/// The form behind the "+" square: a new event for the Calendar app.
struct AddEventForm: View {
    let width: CGFloat
    let accent: Color
    let calendars: [CalendarChoice]
    @State var calendarID: String
    var close: () -> Void = {}
    /// Returns an error text, or nil when the event was saved.
    var save: (NewEvent) -> String?

    @State private var title = ""
    @State private var location = ""
    @State private var start: Date = {
        // The next full hour.
        Calendar.current.nextDate(after: Date(), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? Date()
    }()
    @State private var length: TimeInterval = 3600
    @State private var allDay = false
    @State private var alert = 2
    @State private var month = Date()
    @State private var choosing = false
    @State private var error: String?
    @FocusState private var nameFocused: Bool

    private var alerts: [(String, TimeInterval?)] {
        allDay ? [("None", nil), ("9:00 that day", 9 * 3600), ("9:00 day before", -15 * 3600)]
               : [("None", nil), ("At start", 0), ("10 min", -600), ("30 min", -1800), ("1 h", -3600), ("1 day", -86400)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormHeader(title: "New event", close: close)
            field("Title", text: $title).focused($nameFocused)
            field("Place (optional)", text: $location)
            calendarPicker
            FadeLine()
            MiniMonth(date: $start, month: $month, accent: accent)
            FadeLine()
            HStack {
                chip("All day", on: allDay) { allDay.toggle(); alert = allDay ? 1 : 2 }
                Spacer()
                Text(fmt(start, "d MMM yyyy")).font(.system(size: 13, weight: .semibold))
            }
            if !allDay {
                HStack {
                    Text("Starts").font(.system(size: 12)).opacity(0.6)
                    Spacer()
                    TimeStepper(date: $start)
                }
                HStack {
                    Text("Ends").font(.system(size: 12)).opacity(0.6)
                    Spacer()
                    TimeStepper(date: Binding(
                        get: { start.addingTimeInterval(length) },
                        // An end before the start means "after midnight".
                        set: { length = ($0.timeIntervalSince(start) + 86400).truncatingRemainder(dividingBy: 86400) }))
                }
            }
            Text("Alert").font(.system(size: 12)).opacity(0.6)
            LazyVGridCompat(columns: 3, items: alerts.indices.map { i in
                AnyView(chip(alerts[i].0, on: alert == i) { alert = i }.padding(.horizontal, 2)) })
            if let error { Text(error).font(.system(size: 12)).foregroundStyle(.orange) }
            HStack {
                FormButton(text: "Cancel", fill: Color.primary.opacity(0.1), ink: .primary, action: close)
                Spacer()
                FormButton(text: "Add", fill: accent, ink: .black, action: commit)
            }
        }
        .modifier(FormBackground(width: width))
        .onAppear { month = start; nameFocused = true }
    }

    private var calendarPicker: some View {
        VStack(spacing: 4) {
            let current = calendars.first { $0.id == calendarID }
            row(current?.title ?? "No calendar", color: current?.color, icon: choosing ? "chevron.up" : "chevron.down") {
                choosing.toggle()
            }
            if choosing {
                ForEach(calendars.filter { $0.id != calendarID }) { c in
                    row(c.title, color: c.color, icon: nil) { calendarID = c.id; choosing = false }
                }
            }
        }
    }

    private func row(_ text: String, color: NSColor?, icon: String?, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Circle().fill(Color(nsColor: color ?? .gray)).frame(width: 9, height: 9)
            Text(text).font(.system(size: 13)).lineLimit(1)
            Spacer()
            if let icon { Image(systemName: icon).font(.system(size: 11)).opacity(0.6) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(fieldFill))
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }

    private func field(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .onSubmit(commit)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(fieldFill))
    }

    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Text(text).font(.system(size: 12, weight: on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(on ? Color.black : Color.primary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .frame(maxWidth: text == "All day" ? nil : .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? accent : fieldFill))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }

    private func commit() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { error = "Type a title first."; return }
        let begin = allDay ? Calendar.current.startOfDay(for: start) : start
        error = save(NewEvent(title: name, location: location, calendarID: calendarID, start: begin,
                              end: allDay ? begin : begin.addingTimeInterval(length), allDay: allDay,
                              alertOffset: alerts[min(alert, alerts.count - 1)].1))
    }
}
