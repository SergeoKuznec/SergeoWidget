import SwiftUI

struct NewEvent {
    var title: String
    var location: String
    var calendarID: String
    var start: Date
    var end: Date
    var allDay: Bool
    var alertOffsets: [TimeInterval]   // seconds relative to the start
}

struct CalendarChoice: Identifiable {
    let id: String
    let title: String
    let account: String     // the account's name, usually its mail address
    let accountID: String   // two accounts may share a name
    let color: NSColor
}

/// The form behind the "+" square: a new event for the Calendar app.
struct AddEventForm: View {
    let width: CGFloat
    let accent: Color
    let calendars: [CalendarChoice]
    @State var calendarID: String
    var original: NewEvent? = nil   // set when an existing event is edited
    var repeats = false
    var delete: ((_ following: Bool) -> String?)? = nil
    var close: () -> Void = {}
    /// Returns an error text, or nil when the event was saved.
    var save: (NewEvent, _ following: Bool) -> String?

    @State private var title = ""
    @State private var location = ""
    @State private var start: Date = {
        // The next full hour.
        Calendar.current.nextDate(after: Date(), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? Date()
    }()
    @State private var length: TimeInterval = 3600
    @State private var allDay = false
    @State private var reminders: [Reminder] = [.offset(-600)]
    @State private var travel: TimeInterval?        // the drive to the place, once asked
    @State private var travelError: String?
    @State private var travelTask: Task<Void, Never>?
    @State private var locator = Travel()
    @State private var month = Date()
    @State private var choosing = false
    @State private var error: String?
    @State private var following = false
    @State private var armed = 0   // the press on Delete that waits for the second one
    @State private var deleting = false
    @State private var loadedReminders: [Reminder] = []
    @State private var loaded = false
    @State private var other: (length: TimeInterval, reminders: [Reminder])?   // as it was on the other side of "All day"
    @State private var long = false   // a day or more: its last day stays when the time of the end is chosen
    @State private var endDays = 0    // how many days after the start such an event ends
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormHeader(title: original == nil ? "New event" : "Edit event", close: close)
            field("Title", text: $title).focused($nameFocused)
            field("Place (optional)", text: $location)
            currentCalendar
            // The list of calendars lies over the rest of the form: the window keeps the size it opened with.
            VStack(alignment: .leading, spacing: 10) {
                FadeLine()
                MiniMonth(date: $start, month: $month, accent: accent)
                FadeLine()
                HStack {
                    chip("All day", on: allDay) {
                        allDay.toggle()
                        let before = other
                        other = (length, reminders)
                        if let before {
                            (length, reminders) = before      // switched back: as it was
                        } else {
                            reminders = [.offset(allDay ? -15 * 3600 : -600)]
                            if !allDay && length >= 86000 { length = 3600; long = false; endDays = 0 }
                        }
                    }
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
                            set: {
                                let cal = Calendar.current
                                guard let day = cal.date(byAdding: .day, value: long ? endDays : 0, to: start) else { return }
                                // A longer event keeps its last day; only the time of its end is chosen here.
                                let time = cal.dateComponents([.hour, .minute], from: $0)
                                var end = cal.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? day
                                if (!long || endDays == 0) && end < start { end = cal.date(byAdding: .day, value: 1, to: end) ?? end }
                                length = max(0, end.timeIntervalSince(start))
                        }))
                    }
                }
                reminderList
                if let error { Text(error).font(.system(size: 12)).foregroundStyle(.orange) }
                if original != nil && repeats {
                    Text("This event repeats. Change:").font(.system(size: 12)).opacity(0.6)
                    HStack(spacing: 4) {
                        chip("Only this one", on: !following) { following = false }
                        chip("This and later", on: following) { following = true }
                    }
                }
                HStack {
                    FormButton(text: "Cancel", fill: Color.primary.opacity(0.1), ink: .primary, action: close)
                    Spacer()
                    if delete != nil {
                        // Red and saying so after the first press; a second one within four seconds deletes.
                        FormButton(text: deleting ? "Sure?" : "Delete",
                                   fill: deleting ? Color.red : Color.primary.opacity(0.1),
                                   ink: deleting ? .white : .red, action: pressDelete)
                        Spacer()
                    }
                    FormButton(text: original == nil ? "Add" : "Save", fill: accent, ink: .black, action: commit)
                }
            }
            .opacity(choosing ? 0 : 1)
            .allowsHitTesting(!choosing)
            .overlay(alignment: .top) { if choosing { calendarList } }
        }
        .modifier(FormBackground(width: width))
        .onAppear { load() }
        .onChange(of: location) { countDrive() }
        .onChange(of: start) {
            // A longer event moves as a whole, and its last day may change with the hour.
            if long { endDays = days(from: start, to: start.addingTimeInterval(length)) }
            countDrive()
        }
        .onChange(of: reminders.contains(.leave)) { countDrive() }   // removed: stop asking
        .onDisappear { travelTask?.cancel() }
    }

    // MARK: reminders

    private var placeName: String { location.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// One row per reminder, "+" at the end of the last one.
    private var reminderList: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Alerts").font(.system(size: 12)).opacity(0.6)
            ForEach(Array(reminders.enumerated()), id: \.offset) { i, reminder in
                HStack(spacing: 4) {
                    reminderMenu(i, reminder)
                    square("xmark") { if reminders.indices.contains(i) { reminders.remove(at: i) } }
                    if i == reminders.count - 1 && canAdd {
                        square("plus", action: addReminder)
                    }
                }
            }
            if reminders.isEmpty {
                HStack {
                    Text("No alerts").font(.system(size: 13)).opacity(0.6)
                    Spacer()
                    square("plus", action: addReminder)
                }
            }
            if reminders.contains(.leave) {
                Text(travelNote).font(.system(size: 11)).opacity(travelError == nil ? 0.55 : 1)
                    .foregroundStyle(travelError == nil ? Color.primary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var canAdd: Bool {
        reminders.count < Reminder.most && Reminder.choices(allDay: allDay).contains { !reminders.contains($0) }
    }

    private var travelNote: String {
        if let travelError { return travelError }
        guard !placeName.isEmpty else { return "Type the place above." }
        guard let travel else { return "Counting the drive…" }
        return "Drive \(Int((travel / 60).rounded())) min from here, plus 5 min spare."
    }

    private func reminderMenu(_ i: Int, _ reminder: Reminder) -> some View {
        // "Time to leave" needs a place and a time of day.
        let leave = !allDay && !placeName.isEmpty
        return Menu {
            ForEach((leave ? [Reminder.leave] : []) + Reminder.choices(allDay: allDay), id: \.self) { c in
                Button(c.title(allDay: allDay)) { choose(c, at: i) }
                    .disabled(reminders.contains(c) && c != reminder)
            }
        } label: {
            HStack(spacing: 8) {
                Text(reminder.title(allDay: allDay)).font(.system(size: 13)).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 11)).opacity(0.6)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 9).fill(fieldFill))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
    }

    private func square(_ icon: String, action: @escaping () -> Void) -> some View {
        Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            .frame(width: 28, height: 28)
            .background(RoundedRectangle(cornerRadius: 9).fill(fieldFill))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }

    private func choose(_ c: Reminder, at i: Int) {
        guard reminders.indices.contains(i) else { return }
        reminders[i] = c
        if c == .leave { countDrive() }
    }

    /// The next row starts with the first choice further from the event that is not taken yet.
    private func addReminder() {
        guard reminders.count < Reminder.most else { return }
        let free = Reminder.choices(allDay: allDay).filter { !reminders.contains($0) }
        let order = allDay ? free : free.filter { $0 != .offset(0) } + free.filter { $0 == .offset(0) }
        let last = reminders.reversed().compactMap { r -> TimeInterval? in if case .offset(let s) = r { s } else { nil } }.first
        let next = order.first { if case .offset(let s) = $0, let last { s < last } else { false } } ?? order.first
        if let next { reminders.append(next) }
    }

    private func countDrive() {
        travelTask?.cancel()
        travel = nil
        travelError = nil
        let place = placeName, arriving = start
        guard reminders.contains(.leave), !place.isEmpty else { return }
        travelTask = Task {
            do {
                // Wait for the typing to stop.
                try await Task.sleep(for: .seconds(0.7))
                let seconds = try await locator.seconds(to: place, arriving: arriving)
                try Task.checkCancellation()
                travel = seconds
            } catch {
                if !Task.isCancelled { travelError = error.localizedDescription }
            }
        }
    }

    private func pressDelete() {
        guard deleting else {
            deleting = true
            armed += 1
            let press = armed
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if armed == press { deleting = false } }
            return
        }
        deleting = false
        error = delete?(following)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        nameFocused = original == nil
        if let old = original {
            title = old.title
            location = old.location
            start = old.start
            length = max(0, old.end.timeIntervalSince(old.start))
            long = length >= 23 * 3600
            endDays = days(from: old.start, to: old.end)
            allDay = old.allDay
            reminders = old.alertOffsets.map { Reminder.loaded($0, allDay: old.allDay, start: old.start) }
            loadedReminders = reminders
        }
        month = start
    }

    private func days(from: Date, to: Date) -> Int {
        let cal = Calendar.current
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: from), to: cal.startOfDay(for: to)).day ?? 0)
    }

    private var currentCalendar: some View {
        let current = calendars.first { $0.id == calendarID }
        return row(current?.title ?? "No calendar", note: current?.account, color: current?.color,
                   icon: choosing ? "chevron.up" : "chevron.down") {
            if !calendars.isEmpty { choosing.toggle() }
        }
    }

    /// Grouped by account, so that calendars with the same name can be told apart.
    private var calendarList: some View {
        let accounts = calendars.map(\.accountID).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return ScrollView {
            VStack(spacing: 4) {
                ForEach(accounts, id: \.self) { account in
                    let own = calendars.filter { $0.accountID == account }
                    Text(own.first?.account ?? "").font(.system(size: 11, weight: .semibold)).opacity(0.55)
                        .lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4).padding(.top, account == accounts.first ? 0 : 6)
                    ForEach(own) { c in
                        row(c.title, color: c.color, icon: c.id == calendarID ? "checkmark" : nil) {
                            calendarID = c.id; choosing = false
                        }
                    }
                }
            }
        }
    }

    private func row(_ text: String, note: String? = nil, color: NSColor?, icon: String?,
                     action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Circle().fill(Color(nsColor: color ?? .gray)).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 1) {
                Text(text).font(.system(size: 13)).lineLimit(1)
                if let note { Text(note).font(.system(size: 11)).opacity(0.55).lineLimit(1).truncationMode(.middle) }
            }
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
        // An existing event keeps its start as it is unless the day or the kind of event was changed.
        let asBefore = original?.allDay == true && original?.start == start
        let begin = allDay && !asBefore ? Calendar.current.startOfDay(for: start) : start
        var offsets: [TimeInterval] = []
        for reminder in reminders {
            switch reminder {
            case .offset(let s):
                offsets.append(allDay && Reminder.isWholeDayChoice(s) ? Reminder.wholeDayOffset(s, start: begin) : s)
            case .custom(let s): offsets.append(s)
            case .leave:
                guard !placeName.isEmpty, let travel else {
                    error = "The time to leave is not known yet: wait, or change that alert."
                    return
                }
                offsets.append(-(travel + Reminder.spare).rounded())
            }
        }
        var end = allDay ? begin : begin.addingTimeInterval(length)
        var alerts = offsets.sorted()   // two alarms at one time stay two
        if let old = original {
            if allDay && old.allDay {
                // Moved by whole days, a longer event keeps all of them.
                let cal = Calendar.current
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: old.start), to: begin).day ?? 0
                end = cal.date(byAdding: .day, value: days, to: old.end) ?? old.end
            }
            if reminders == loadedReminders && allDay == old.allDay && (!allDay || begin == old.start) { alerts = old.alertOffsets }
        }
        error = save(NewEvent(title: title == original?.title ? title : name, location: location, calendarID: calendarID, start: begin, end: end,
                              allDay: allDay, alertOffsets: alerts), following)
    }
}
