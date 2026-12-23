import SwiftUI

private let en = Locale(identifier: "en_GB")

func fmt(_ date: Date, _ template: String) -> String {
    let f = DateFormatter()
    f.locale = en
    f.dateFormat = template
    return f.string(from: date)
}

struct PanelView: View {
    @ObservedObject var model: Model
    var editCountdown: () -> Void = {}
    var openCalendar: () -> Void = {}
    var showCountdowns: () -> Void = {}
    var addEvent: () -> Void = {}
    var openSettings: () -> Void = {}
    var addApp: () -> Void = {}
    var maxRows = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.compactDate {
                HStack(spacing: 8) {
                    GearSquare(action: openSettings)
                    DateTitle(model: model)
                    AddSquare(action: addEvent)
                }
            } else {
                MonthView(model: model, addEvent: addEvent, openSettings: openSettings)
            }
            FadeLine()
            if model.denied {
                Text("No access to the calendar.\nSystem Settings → Privacy & Security → Calendars → SergeoWidget: “Full Access”.")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                AgendaView(model: model, maxRows: maxRows).onTapGesture(count: 2, perform: openCalendar)
            }
            if model.showApps { AppsRow(model: model, add: addApp) }
            FadeLine()
            if model.showShelf { ShelfView(model: model, width: model.width - 32) }
            BatteryRow(devices: model.showBatteries ? model.devices : [], scale: model.batteryScale,
                       color: Color(nsColor: model.batteryColor.nsColor), available: model.width - 32,
                       countdown: model.countdown, now: model.now, editCountdown: editCountdown,
                       showCountdowns: showCountdowns)
        }
        .padding(16)
        .frame(width: model.width)
        .fixedSize(horizontal: false, vertical: true)
        // Own solid background: stays dark over any wallpaper and behind any window.
        .background(PanelBackground(color: model.panelColor))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.10)))
        .foregroundStyle(model.panelColor.text)
        .environment(\.colorScheme, model.panelColor.scheme)
        .offset(y: model.lifted ? -Model.lift : 0)
        .animation(.timingCurve(0.45, 0, 0.55, 1, duration: model.liftDuration), value: model.lifted)
        .padding(.top, Model.lift)   // room to rise into
        .coordinateSpace(name: "panel")
    }
}

/// Where the buttons are inside the panel's window, so their windows can come out right there.
@MainActor
enum ButtonSpots {
    static var frames: [String: CGRect] = [:]
}

extension View {
    func spot(_ name: String) -> some View {
        background(GeometryReader { g in
            Color.clear
                .onAppear { ButtonSpots.frames[name] = g.frame(in: .named("panel")) }
                .onChange(of: g.frame(in: .named("panel"))) { _, f in ButtonSpots.frames[name] = f }
        })
    }
}

/// Same outline as the countdown square.
struct AddSquare: View {
    let action: () -> Void

    var body: some View {
        ZStack {
            SquareGauge(radius: 8).stroke(Color.primary.opacity(0.14), lineWidth: 2.5)
            Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
        }
        .frame(width: 30, height: 30)
        .spot("add")
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .help("New event")
    }
}

/// Keeps the side panel open while the pointer is away. No outline, so that it takes little room.
struct PinButton: View {
    @ObservedObject var model: Model

    var body: some View {
        Image(systemName: model.pinned ? "pin.fill" : "pin")
            .font(.system(size: 13, weight: .semibold))
            .rotationEffect(.degrees(model.pinned ? 0 : 45))
            .foregroundStyle(model.pinned ? Color(nsColor: model.batteryColor.nsColor) : Color.primary.opacity(0.6))
            .frame(width: 30, height: 22)
            .contentShape(Rectangle())
            .onTapGesture { model.pinned.toggle() }
            .help(model.pinned ? "Unpin: hide when the pointer leaves" : "Pin: keep the panel open")
    }
}

struct MonthView: View {
    @ObservedObject var model: Model
    var addEvent: () -> Void
    var openSettings: () -> Void = {}
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(fmt(model.shownMonth, "LLLL yyyy").capitalized(with: en))
                    .font(.system(size: 16, weight: .semibold))
                    .onTapGesture { model.monthOffset = 0 }
                Spacer()
                GearSquare(action: openSettings)
                AddSquare(action: addEvent)
                arrow("chevron.left", -1)
                arrow("chevron.right", 1)
            }
            LazyVGridCompat(columns: 7, items: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"].map { AnyView(
                Text($0).font(.system(size: 10, weight: .medium)).opacity(PanelColor.faded(0.45))) })
            LazyVGridCompat(columns: 7, items: model.gridDays.map { AnyView(cell($0)) })
        }
    }

    private func arrow(_ icon: String, _ step: Int) -> some View {
        Image(systemName: icon).font(.system(size: 12, weight: .semibold))
            .frame(width: 26, height: 22).contentShape(Rectangle())
            .onTapGesture { model.monthOffset += step }
    }

    private func cell(_ day: Date) -> some View {
        let cal = model.cal
        let inMonth = cal.isDate(day, equalTo: model.shownMonth, toGranularity: .month)
        let today = cal.isDate(day, inSameDayAs: model.now)
        let weekend = cal.isDateInWeekend(day)
        let target = model.countdowns.contains { cal.isDate($0.date, inSameDayAs: day) }
        return VStack(spacing: 1) {
            Text("\(cal.component(.day, from: day))")
                .font(.system(size: 12, weight: today ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(today ? .white : weekend ? Color(red: 1, green: 0.55, blue: 0.52) : Color.primary)
                .frame(width: 24, height: 22)
                .background(Circle().fill(today ? Color.red : .clear))
                .overlay(Circle().strokeBorder(target ? Color(red: 0.62, green: 0.55, blue: 1) : .clear, lineWidth: 1.5))
            HStack(spacing: 2) {
                ForEach(Array((model.dots[day] ?? []).prefix(3).enumerated()), id: \.offset) { _, c in
                    Circle().fill(Color(nsColor: c)).frame(width: 4, height: 4)
                }
            }
            .frame(height: 4)
        }
        .opacity(inMonth ? 1 : 0.28)
    }
}

/// Plain equal-width grid (renders also in ImageRenderer snapshots).
struct LazyVGridCompat: View {
    let columns: Int
    let items: [AnyView]

    var body: some View {
        VStack(spacing: 3) {
            ForEach(0..<((items.count + columns - 1) / columns), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { col in
                        let i = row * columns + col
                        Group { if i < items.count { items[i] } else { Color.clear } }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

struct AgendaView: View {
    @ObservedObject var model: Model
    let maxRows: Int

    private struct Day: Identifiable {
        var id: Date { date }
        let date: Date
        let holidays: [Event]
        let timed: [Event]
    }

    /// Today with everything (ended events too), then the following days up to the row limit.
    private var days: [Day] {
        let cal = model.cal
        let today = cal.startOfDay(for: model.now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let groups = Dictionary(grouping: model.events) { max(cal.startOfDay(for: $0.start), today) }
        var left = maxRows
        var result: [Day] = []
        for date in groups.keys.sorted() {
            if date == tomorrow && !model.showTomorrow { continue }
            if date > tomorrow && !model.showLater { continue }
            if date > today && left <= 0 { break }
            let all = groups[date]!
            let holidays = all.filter(\.allDay).sorted { ($0.allDayRank, $0.title) < ($1.allDayRank, $1.title) }
            left -= (holidays.count + 1) / 2
            var timed = all.filter { !$0.allDay }
            if date > today { timed = Array(timed.prefix(max(left, 0))) }
            left -= timed.count
            result.append(Day(date: date, holidays: holidays, timed: timed))
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if days.isEmpty {
                Text("No upcoming events").font(.system(size: 12)).opacity(PanelColor.faded(0.55))
            }
            ForEach(days) { day in
                let isToday = model.cal.isDate(day.date, inSameDayAs: model.now)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title(day.date)).font(.system(size: 11, weight: .semibold)).opacity(PanelColor.faded(0.55))
                    allDay(day.holidays)
                    if isToday {
                        timeline(day.timed)
                    } else {
                        ForEach(day.timed) { e in card(e) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// All-day entries, two side by side; a lone last one takes the whole width.
    private func allDay(_ events: [Event]) -> some View {
        ForEach(Array(stride(from: 0, to: events.count, by: 2)), id: \.self) { i in
            HStack(spacing: 5) {
                ForEach(events[i..<min(i + 2, events.count)]) { e in chip(e) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chip(_ e: Event) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: e.color)).frame(width: 3)
            Text(e.title).font(.system(size: 12, weight: .medium)).lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5).padding(.leading, 7).padding(.trailing, e.editable ? 0 : 7)
        .frame(maxHeight: .infinity)
        .modifier(holdToEdit(e))
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.07)))
    }

    /// The bar follows the colour chosen for the batteries.
    private var barColor: Color { Color(nsColor: model.batteryColor.nsColor) }

    /// Today's events with a bar on the left that fills from top to bottom.
    private func timeline(_ events: [Event]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.element.id) { i, e in
                let last = i == events.count - 1
                let next = last ? e.end : events[i + 1].start
                HStack(spacing: 5) {
                    Color.clear.frame(width: 9, height: 0)
                    card(e).opacity(e.end <= model.now ? PanelColor.faded(0.45) : 1)
                }
                .padding(.bottom, last ? 0 : 5)
                .overlay(alignment: .leading) { segment(progress(e.start, next), first: i == 0, last: last) }
            }
        }
    }

    private func progress(_ from: Date, _ to: Date) -> Double {
        if model.now < from { return 0 }
        let length = to.timeIntervalSince(from)
        return length > 0 ? min(1, model.now.timeIntervalSince(from) / length) : 1
    }

    private func segment(_ fraction: Double, first: Bool, last: Bool) -> some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                Color.primary.opacity(0.14)
                barColor.frame(height: g.size.height * fraction)
            }
            .frame(width: 5)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .top) {
                // The column is as wide as the dot: anything reaching outside it can be cut off on screen.
                if fraction > 0 && fraction < 1 {
                    Circle().fill(barColor).overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                        .frame(width: 9, height: 9).offset(y: g.size.height * fraction - 4.5)
                }
            }
        }
        .frame(width: 9)
    }

    private func card(_ e: Event) -> some View {
        row(color: e.color, title: e.title, subtitle: e.location,
            time: fmt(e.start, "HH:mm"), until: e.end > e.start ? fmt(e.end, "HH:mm") : nil, note: soon(e),
            event: e)
    }

    private func holdToEdit(_ e: Event) -> HoldToEdit {
        HoldToEdit(name: "event " + e.id, color: barColor, action: e.editable ? { model.editEvent(e) } : nil)
    }

    private func title(_ date: Date) -> String {
        let cal = model.cal
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: model.now), to: date).day ?? 0
        let full = fmt(date, "EEEE, d MMMM").uppercased(with: en)
        return n == 0 ? "TODAY" : n == 1 ? "TOMORROW" : full
    }

    private func soon(_ e: Event) -> String? {
        if e.end <= model.now { return nil }
        if e.start <= model.now { return "now" }
        let m = Int((e.start.timeIntervalSince(model.now) / 60).rounded(.up))
        if m >= 180 { return nil }
        return m < 60 ? "in \(m) min" : "in \(m / 60) h \(m % 60) min"
    }

    private func row(color: NSColor, title: String, subtitle: String?, time: String, until: String?, note: String?, event: Event) -> some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: color)).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                if let s = subtitle, !s.isEmpty {
                    Text(s.replacingOccurrences(of: "\n", with: ", ")).font(.system(size: 11)).opacity(PanelColor.faded(0.55)).lineLimit(1)
                }
                if let note { Text(note).font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange) }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(time).font(.system(size: 12)).opacity(0.85)
                if let until { Text(until).font(.system(size: 11)).opacity(PanelColor.faded(0.45)) }
            }
            .monospacedDigit()
        }
        .padding(.vertical, 5).padding(.leading, 7).padding(.trailing, event.editable ? 0 : 7)
        .modifier(holdToEdit(event))
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.07)))
    }
}

/// Horizontal separator: clear in the middle, fading out to nothing at both ends.
struct FadeLine: View {
    var body: some View {
        LinearGradient(colors: [.primary.opacity(0), .primary.opacity(0.7), .primary.opacity(0)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(height: 1)
    }
}

/// Rounded square whose outline starts at top centre and runs clockwise, so trim() reads like a gauge.
struct SquareGauge: Shape {
    var radius: CGFloat = 7

    func path(in r: CGRect) -> Path {
        let c = radius
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        for (corner, next) in [(CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)),
                               (CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)),
                               (CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY)),
                               (CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY))] {
            p.addArc(tangent1End: corner, tangent2End: next, radius: c)
        }
        p.closeSubpath()
        return p
    }
}

struct BatteryRow: View {
    let devices: [Device]
    let scale: Double
    let color: Color
    let available: CGFloat
    let countdown: Countdown?
    let now: Date
    let editCountdown: () -> Void
    let showCountdowns: () -> Void

    var body: some View {
        let gap: CGFloat = 14
        let n = CGFloat(devices.count + 1)   // plus the countdown tile
        // Shrinks when many devices would not fit into the panel.
        // 16: margin at both ends; 30: the countdown label sticking out of its square.
        let side = min(26 * scale, (available - 16 - 30 - gap * n - 2) / n)   // one more gap and the 2 pt spacer
        let k = side / 26
        HStack(alignment: .top, spacing: gap) {
            ForEach(devices) { d in
                VStack(spacing: 2 * k) {
                    ZStack {
                        SquareGauge(radius: 7 * k).stroke(Color.primary.opacity(0.14), lineWidth: 2.5 * k)
                        SquareGauge(radius: 7 * k).trim(from: 0, to: Double(d.percent) / 100)
                            .stroke(d.percent <= 20 ? Color.red : color, style: StrokeStyle(lineWidth: 2.5 * k, lineCap: .round))
                        Image(systemName: d.icon).font(.system(size: 11 * k))
                    }
                    .frame(width: side, height: side)
                    .overlay(alignment: .top) {
                        if d.charging { Image(systemName: "bolt.fill").font(.system(size: 8 * k)).foregroundStyle(color).offset(y: -5 * k) }
                    }
                    Text("\(d.percent)%").font(.system(size: max(9, 8 * k))).monospacedDigit().opacity(0.75).fixedSize()
                }
                .frame(width: side)
                .help(d.name)
            }
            if !devices.isEmpty {
                // Invisible: keeps the countdown a little apart from the batteries.
                Color.clear.frame(width: 2, height: side)
            }
            countdownTile(side: side, k: k)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 3 * k)
    }

    /// Same square as a battery; the outline fills counter-clockwise, with a dot at its head.
    private func countdownTile(side: CGFloat, k: CGFloat) -> some View {
        let passed = countdown?.passed(now) ?? 0
        let left = countdown?.left(now) ?? "countdown"
        let gauge = SquareGauge(radius: 7 * k)
        return VStack(spacing: 2 * k) {
            ZStack {
                gauge.stroke(Color.primary.opacity(0.14), lineWidth: 2.5 * k)
                Group {
                    gauge.trim(from: 0, to: passed).stroke(color, style: StrokeStyle(lineWidth: 2.5 * k, lineCap: .round))
                    if countdown != nil {
                        GeometryReader { g in
                            let head = gauge.path(in: CGRect(origin: .zero, size: g.size))
                                .trimmedPath(from: 0, to: max(0.001, passed)).currentPoint ?? .zero
                            Circle().fill(color).overlay(Circle().strokeBorder(.white, lineWidth: 1.2 * k))
                                .frame(width: 6 * k, height: 6 * k).position(head)
                        }
                    }
                }
                .scaleEffect(x: -1)   // mirrored: runs the other way round
                Image(systemName: countdown == nil ? "plus" : "hourglass").font(.system(size: 11 * k))
            }
            .frame(width: side, height: side)
            .spot("countdown")
            .contentShape(Rectangle())
            .onTapGesture(perform: editCountdown)
            // Thin upright button right beside the square: the list of all countdowns. An overlay,
            // so the wider label underneath does not push it away.
            .overlay(alignment: .trailing) {
                Image(systemName: "chevron.compact.right").font(.system(size: 17, weight: .bold)).opacity(0.8)
                    .frame(width: 12, height: side)
                    .spot("list")
                    .contentShape(Rectangle())
                    .onTapGesture(perform: showCountdowns)
                    .help("All countdowns")
                    .offset(x: 18)
            }
            Text(left).font(.system(size: max(9, 8 * k))).monospacedDigit().opacity(0.75).fixedSize()
        }
        .frame(minWidth: side)
        .help(countdown?.title ?? "Countdown")
    }
}

/// Countdown settings, drawn in the same style as the panel.
struct CountdownEditor: View {
    @State var title: String
    @State var date: Date
    let width: CGFloat
    let accent: Color
    var holidays: [(title: String, date: Date)] = []
    var existing: Countdown?
    var close: () -> Void = {}
    var save: (Countdown?) -> Void   // nil: remove the edited one

    @State private var month = Date()
    @State private var picking = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FormHeader(title: existing == nil ? "New countdown" : "Edit countdown", close: close)
            TextField("Name, e.g. Vacation", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($nameFocused)
                .onSubmit(commit)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(box)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(nameFocused ? accent : .clear, lineWidth: 1.5))
            if !holidays.isEmpty {
                HStack {
                    Image(systemName: "gift").foregroundStyle(accent)
                    Text(picking ? "Back to calendar" : "Holidays and birthdays").font(.system(size: 13))
                    Spacer()
                    Image(systemName: picking ? "chevron.up" : "chevron.down").font(.system(size: 11)).opacity(PanelColor.faded(0.6))
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(box)
                .contentShape(Rectangle())
                .onTapGesture { picking.toggle() }
            }
            FadeLine()
            // Same height for both, so the window does not jump.
            Group { if picking { holidayList } else { MiniMonth(date: $date, month: $month, accent: accent) } }
                .frame(height: 196, alignment: .top)
            FadeLine()
            HStack(spacing: 6) {
                Text(fmt(date, "d MMM yyyy")).font(.system(size: 14, weight: .semibold))
                Spacer()
                TimeStepper(date: $date)
            }
            HStack {
                FormButton(text: existing == nil ? "Cancel" : "Remove", fill: Color.primary.opacity(0.1), ink: .primary) {
                    if existing == nil { close() } else { save(nil) }
                }
                Spacer()
                FormButton(text: "Save", fill: accent, ink: .black, action: commit)
            }
        }
        .modifier(FormBackground(width: width))
        .onAppear { month = date; nameFocused = true }
    }

    private var box: some View { RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.08)) }

    private func commit() {
        let t = title.trimmingCharacters(in: .whitespaces)
        var result = Countdown(title: t.isEmpty ? "Event" : t, date: date)
        if let existing {
            result.id = existing.id
            // Renaming does not restart the outline.
            if existing.date == date { result.start = existing.start }
        }
        save(result)
    }

    private var holidayList: some View {
        ScrollView {
            VStack(spacing: 5) {
                ForEach(holidays.indices, id: \.self) { i in
                    HStack {
                        Text(holidays[i].title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(fmt(holidays[i].date, "d MMM")).font(.system(size: 11)).opacity(PanelColor.faded(0.55))
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(box)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        title = holidays[i].title
                        date = holidays[i].date
                        month = date
                        picking = false
                    }
                }
            }
        }
    }
}
