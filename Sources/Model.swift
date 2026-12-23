import AppKit
import EventKit

struct Event: Identifiable {
    // Stays the same from one reload to the next, so that a row is not rebuilt while it is being held.
    var id: String { "\(eventID ?? title)|\(start.timeIntervalSince1970)" }
    let title: String
    let location: String?
    let start: Date
    let end: Date
    let allDay: Bool
    let color: NSColor
    var birthday = false
    var alerts: [Date] = []   // when the calendar says to warn about it
    var eventID: String? = nil
    var editable = false

    /// Order of all-day entries: birthdays, then weather, then the rest.
    var allDayRank: Int {
        let t = title.lowercased()
        if birthday || ["birthday", "рожден", "dzimšanas", "🎂"].contains(where: t.contains) { return 0 }
        return t.contains("°") ? 1 : 2
    }
}

struct Countdown: Identifiable {
    var id = UUID().uuidString
    var title: String
    var date: Date
    var start = Date()   // when it was set: the outline shows how much of the wait has passed

    func passed(_ now: Date) -> Double {
        let total = date.timeIntervalSince(start)
        return total > 0 ? min(1, max(0, now.timeIntervalSince(start) / total)) : 1
    }

    func left(_ now: Date) -> String {
        let m = max(0, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        return m == 0 ? "now!" : m >= 1440 ? "\(m / 1440)d \(m / 60 % 24)h \(m % 60)m" : "\(m / 60)h \(m % 60)m"
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var now = Date()
    @Published var monthOffset = 0 { didSet { reload() } }
    @Published var events: [Event] = []          // upcoming list
    @Published var dots: [Date: [NSColor]] = [:] // shown month grid
    @Published var denied = false
    @Published var countdowns: [Countdown] = []

    /// Running ones by date, then the finished ones.
    var sortedCountdowns: [Countdown] {
        countdowns.sorted { ($0.date <= now ? 1 : 0, $0.date) < ($1.date <= now ? 1 : 0, $1.date) }
    }

    /// The one in the square: the nearest still running; a finished one stays for ten minutes.
    var countdown: Countdown? {
        countdowns.filter { $0.date > now.addingTimeInterval(-600) }.min { $0.date < $1.date }
    }

    @Published var devices: [Device] = []

    // Options from the right-click menu.
    @Published var showTomorrow = Model.flag("showTomorrow", true) { didSet { UserDefaults.standard.set(showTomorrow, forKey: "showTomorrow") } }
    @Published var showLater = Model.flag("showLater", true) { didSet { UserDefaults.standard.set(showLater, forKey: "showLater") } }
    @Published var compactDate = Model.flag("compactDate", true) { didSet { UserDefaults.standard.set(compactDate, forKey: "compactDate"); monthOffset = 0 } }
    @Published var showBatteries = Model.flag("showBatteries", true) { didSet { UserDefaults.standard.set(showBatteries, forKey: "showBatteries") } }
    @Published var batteryScale = UserDefaults.standard.object(forKey: "batteryScale") as? Double ?? 2 { didSet { UserDefaults.standard.set(batteryScale, forKey: "batteryScale") } }
    @Published var showShelf = Model.flag("showShelf", true) { didSet { UserDefaults.standard.set(showShelf, forKey: "showShelf") } }
    @Published var shelfMoves = Model.flag("shelfMoves", true) { didSet { UserDefaults.standard.set(shelfMoves, forKey: "shelfMoves") } }
    @Published var shelf = (UserDefaults.standard.stringArray(forKey: "shelf") ?? []).map { URL(fileURLWithPath: $0) } { didSet { UserDefaults.standard.set(shelf.map(\.path), forKey: "shelf") } }
    func addToShelf(_ urls: [URL]) {
        for url in urls where url.isFileURL && !shelf.contains(where: { $0.path == url.path }) { shelf.append(url) }
    }
    @Published var showApps = Model.flag("showApps", true) { didSet { UserDefaults.standard.set(showApps, forKey: "showApps") } }
    @Published var apps = (UserDefaults.standard.stringArray(forKey: "apps") ?? []).filter { FileManager.default.fileExists(atPath: $0) } { didSet { UserDefaults.standard.set(apps, forKey: "apps") } }
    @Published var panelColor = PanelColor.current { didSet { UserDefaults.standard.set(panelColor.rawValue, forKey: "panelColor"); panelOpacity = panelColor.opacity } }
    /// The slider's value for the chosen colour.
    @Published var panelOpacity = PanelColor.current.opacity {
        didSet { if panelOpacity != panelColor.opacity { UserDefaults.standard.set(panelOpacity, forKey: panelColor.opacityKey) } }
    }
    @Published var batteryColor = BatteryColor(rawValue: UserDefaults.standard.string(forKey: "batteryColor") ?? "") ?? .mint { didSet { UserDefaults.standard.set(batteryColor.rawValue, forKey: "batteryColor") } }
    // The old on/off "wide" option becomes ×1.5.
    @Published var widthScale = UserDefaults.standard.object(forKey: "widthScale") as? Double ?? (Model.flag("wide", false) ? 1.5 : 1.2) { didSet { UserDefaults.standard.set(widthScale, forKey: "widthScale") } }
    var width: CGFloat { 320 * widthScale }
    static let appSizes: [(String, Double)] = [("Small", 40), ("Medium", 50), ("Large", 62)]
    @Published var appSize = UserDefaults.standard.object(forKey: "appSize") as? Double ?? 62 { didSet { UserDefaults.standard.set(appSize, forKey: "appSize") } }
    /// Seconds the opened panel stays after the pointer has left it.
    static let hideDelays: [(String, Double)] = [("At once", 0), ("0.5 s", 0.5), ("1 s", 1), ("2 s", 2)]
    @Published var hideDelay = UserDefaults.standard.object(forKey: "hideDelay") as? Double ?? 0.5 { didSet { UserDefaults.standard.set(hideDelay, forKey: "hideDelay") } }
    /// How far below the middle of the left edge the closed drop sits, in points; set by dragging it.
    @Published var dropOffset = CGFloat(UserDefaults.standard.double(forKey: "dropOffset"))
    /// A card that flows out of the drop stays at its height, but never off the screen.
    func cardOffset(_ card: CGFloat, in screen: CGFloat) -> CGFloat {
        let room = max(0, (screen - card) / 2 - 30)
        return min(room, max(-room, dropOffset))
    }
    @Published var barBrow = UserDefaults.standard.bool(forKey: "barBrow") { didSet { UserDefaults.standard.set(barBrow, forKey: "barBrow"); barBend = 0 } }
    // The side bar and the drop have two widths of their own; see SidebarView.wide.
    @Published var barWide = UserDefaults.standard.bool(forKey: "barWide") { didSet { UserDefaults.standard.set(barWide, forKey: "barWide") } }
    @Published var dateStyle = DateStyle(rawValue: UserDefaults.standard.string(forKey: "dateStyle") ?? "") ?? .ubuntu { didSet { UserDefaults.standard.set(dateStyle.rawValue, forKey: "dateStyle"); UserDefaults.standard.set(dateLanguage.rawValue, forKey: "dateLanguage") } }
    // Until 2.5 the language was one of the "styles": such a choice is read from there.
    @Published var dateLanguage = DateLanguage(rawValue: UserDefaults.standard.string(forKey: "dateLanguage") ?? UserDefaults.standard.string(forKey: "dateStyle") ?? "") ?? .english { didSet { UserDefaults.standard.set(dateLanguage.rawValue, forKey: "dateLanguage") } }
    @Published var dateScale = UserDefaults.standard.object(forKey: "dateScale") as? Double ?? 1.5 { didSet { UserDefaults.standard.set(dateScale, forKey: "dateScale") } }
    // The panel rises a little while the countdown drawer is out. Drawn inside the window:
    // moving the window itself steps point by point and looks jerky.
    static let lift: CGFloat = 6
    @Published var lifted = false
    var liftDuration = 0.0
    @Published var showAlerts = Model.flag("showAlerts", true) { didSet { UserDefaults.standard.set(showAlerts, forKey: "showAlerts") } }
    @Published var alertSound = Model.flag("alertSound", true) { didSet { UserDefaults.standard.set(alertSound, forKey: "alertSound") } }
    @Published var sidebar = Model.flag("sidebar", true) { didSet { UserDefaults.standard.set(sidebar, forKey: "sidebar") } }
    @Published var barCompact = Model.flag("barCompact", true) { didSet { UserDefaults.standard.set(barCompact, forKey: "barCompact") } }
    @Published var shelfCard = false    // the small file shelf has flowed out of the drop
    @Published var shelfShape = false   // the drop's shape is that card's, also while it flows back
    @Published var barOpen = false
    /// The side panel stays open until unpinned.
    @Published var pinned = UserDefaults.standard.bool(forKey: "pinned") { didSet { UserDefaults.standard.set(pinned, forKey: "pinned") } }
    // A notification that the compact bar's drop turns into.
    struct DropAlert {
        let event: Event
        let countdownDone: Bool
        let size: CGSize
    }
    @Published var dropAlert: DropAlert?
    @Published var dropAlertOut = false
    @Published var barNear = false   // the pointer is close to the drop of the compact bar
    @Published var barBend: CGFloat = 0   // the pointer's height against the drop, which leans after it
    private(set) var hiddenCalendars = Set(UserDefaults.standard.stringArray(forKey: "hiddenCalendars") ?? [])

    private static func flag(_ key: String, _ def: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? def
    }

    var calendars: [EKCalendar] {
        granted ? store.calendars(for: .event).sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) } : []
    }

    /// Calendars a new event can go to (hidden ones are left out: it would not show up).
    var writableCalendars: [CalendarChoice] {
        calendars.filter { $0.allowsContentModifications && !hiddenCalendars.contains($0.calendarIdentifier) }
            .map { CalendarChoice(id: $0.calendarIdentifier, title: $0.title, account: $0.source.title,
                                  accountID: $0.source.sourceIdentifier, color: $0.color ?? .systemBlue) }
    }

    var preferredCalendarID: String {
        let ids = writableCalendars.map(\.id)
        let wanted = [UserDefaults.standard.string(forKey: "newEventCalendar"),
                      granted ? store.defaultCalendarForNewEvents?.calendarIdentifier : nil]
        return wanted.compactMap { $0 }.first { ids.contains($0) } ?? ids.first ?? ""
    }

    func add(_ new: NewEvent) throws {
        guard let calendar = store.calendar(withIdentifier: new.calendarID) else {
            throw NSError(domain: "SergeoWidget", code: 1, userInfo: [NSLocalizedDescriptionKey: "No calendar to add to."])
        }
        let event = EKEvent(eventStore: store)
        event.title = new.title
        event.location = new.location.isEmpty ? nil : new.location
        event.calendar = calendar
        event.startDate = new.start
        event.endDate = new.end
        event.isAllDay = new.allDay
        // Replace whatever default alert the calendar puts on new events.
        event.alarms = new.alertOffsets.map { EKAlarm(relativeOffset: $0) }
        try store.save(event, span: .thisEvent)
        UserDefaults.standard.set(new.calendarID, forKey: "newEventCalendar")
        reload()
    }

    /// Opens the form for an existing event; set by the app.
    var editEvent: (Event) -> Void = { _ in }

    /// The calendar's own record of one occurrence.
    private func record(_ event: Event) -> EKEvent? {
        guard let id = event.eventID else { return nil }
        let near = store.predicateForEvents(withStart: event.start.addingTimeInterval(-86400),
                                            end: max(event.end, event.start).addingTimeInterval(86400), calendars: nil)
        return store.events(matching: near).first { $0.eventIdentifier == id && $0.startDate == event.start }
    }

    /// What the form shows for an event, and whether it repeats.
    func draft(_ event: Event) -> (NewEvent, repeats: Bool)? {
        guard let e = record(event) else { return nil }
        // "Warn when I arrive/leave" alarms have no time of their own: they are left as they are.
        let offsets = (e.alarms ?? []).filter { $0.proximity == .none }
            .map { a in a.absoluteDate.map { $0.timeIntervalSince(e.startDate) } ?? a.relativeOffset }
        let draft = NewEvent(title: e.title ?? "", location: e.location ?? "", calendarID: e.calendar.calendarIdentifier,
                             start: e.startDate, end: e.endDate, allDay: e.isAllDay, alertOffsets: offsets.sorted())
        return (draft, e.hasRecurrenceRules)
    }

    /// Writes only what was changed, so that everything the form does not show stays as it was.
    func update(_ event: Event, from old: NewEvent, to new: NewEvent, following: Bool) throws {
        func fail(_ text: String) -> NSError {
            NSError(domain: "SergeoWidget", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
        }
        guard let e = record(event) else { throw fail("This event is no longer there.") }
        if new.title != old.title { e.title = new.title }
        if new.location != old.location { e.location = new.location.isEmpty ? nil : new.location }
        if new.calendarID != old.calendarID {
            guard let calendar = store.calendar(withIdentifier: new.calendarID) else { throw fail("No such calendar.") }
            e.calendar = calendar
        }
        if new.allDay != old.allDay || new.start != old.start || new.end != old.end {
            e.isAllDay = new.allDay
            e.startDate = new.start
            e.endDate = new.end
        }
        if new.alertOffsets != old.alertOffsets {
            // An alarm that stays is left as it is (it may have a fixed date, a sound or a mail address).
            var wanted = new.alertOffsets
            let kept = (e.alarms ?? []).filter { a in
                if a.proximity != .none { return true }
                let offset = a.absoluteDate.map { $0.timeIntervalSince(old.start) } ?? a.relativeOffset
                guard let i = wanted.firstIndex(of: offset) else { return false }
                wanted.remove(at: i)
                return true
            }
            e.alarms = kept + wanted.map { EKAlarm(relativeOffset: $0) }
        }
        do {
            try store.save(e, span: following ? .futureEvents : .thisEvent)
        } catch {
            store.reset()   // forget the changes that did not go through
            reload()
            throw error
        }
        reload()
    }

    /// Removes one occurrence, or it and all the later ones.
    func delete(_ event: Event, following: Bool) throws {
        guard let e = record(event) else {
            throw NSError(domain: "SergeoWidget", code: 1, userInfo: [NSLocalizedDescriptionKey: "This event is no longer there."])
        }
        do {
            try store.remove(e, span: following ? .futureEvents : .thisEvent)
        } catch {
            store.reset()
            reload()
            throw error
        }
        reload()
    }

    func toggleCalendar(_ id: String) {
        hiddenCalendars.formSymmetricDifference([id])
        UserDefaults.standard.set(Array(hiddenCalendars), forKey: "hiddenCalendars")
        reload()
    }

    private let store = EKEventStore()
    private var granted = false
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "en_GB")
        c.firstWeekday = 2
        return c
    }()

    var shownMonth: Date {
        let first = cal.dateInterval(of: .month, for: now)!.start
        return cal.date(byAdding: .month, value: monthOffset, to: first)!
    }

    /// 42 cells starting on the Monday on or before the 1st of the shown month.
    var gridDays: [Date] {
        let first = shownMonth
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -lead, to: first)!
        let count = lead + cal.range(of: .day, in: .month, for: first)!.count
        return (0..<((count + 6) / 7 * 7)).map { cal.date(byAdding: .day, value: $0, to: start)! }
    }

    func start() {
        loadCountdown()
        devices = Devices.read()
        store.requestFullAccessToEvents { ok, _ in
            Task { @MainActor in
                self.granted = ok
                self.denied = !ok
                if !ok { UserDefaults.standard.set("access denied", forKey: "status") }
                self.reload()
            }
        }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            Task { @MainActor in self.reload() }
        }
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            Task { @MainActor in self.tick() }
        }
        for name in [NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in self.tick() }
            }
        }
    }

    private func tick() {
        now = Date()
        devices = Devices.read()
        // Access may have been granted later in System Settings.
        if !granted, EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            granted = true
            denied = false
            store.reset()
        }
        reload()
    }

    func reload() {
        guard granted else { return }
        let today = cal.startOfDay(for: now)
        let horizon = cal.date(byAdding: .day, value: 30, to: today)!
        events = fetch(today, horizon).filter { $0.end > today }

        var map: [Date: [NSColor]] = [:]
        let days = gridDays
        let gridEnd = cal.date(byAdding: .day, value: 1, to: days.last!)!
        for e in fetch(days.first!, gridEnd) {
            var day = cal.startOfDay(for: max(e.start, days.first!))
            while day < min(e.end, gridEnd) {
                if !(map[day]?.contains(e.color) ?? false) { map[day, default: []].append(e.color) }
                day = cal.date(byAdding: .day, value: 1, to: day)!
            }
        }
        dots = map
        // Diagnostics: counts only, no event contents.
        UserDefaults.standard.set("access ok, upcoming: \(events.count)", forKey: "status")
    }

    private func fetch(_ from: Date, _ to: Date) -> [Event] {
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)
        return store.events(matching: predicate)
            .filter { $0.status != .canceled && !hiddenCalendars.contains($0.calendar.calendarIdentifier) }
            .map { e -> Event in
                // "Warn when I arrive/leave" alarms have no time of their own.
                let alerts = (e.alarms ?? []).filter { $0.proximity == .none }
                    .map { $0.absoluteDate ?? e.startDate.addingTimeInterval($0.relativeOffset) }
                return Event(title: e.title ?? "", location: e.location, start: e.startDate, end: e.endDate,
                             allDay: e.isAllDay, color: e.calendar.color ?? .systemBlue,
                             birthday: e.calendar.type == .birthday, alerts: alerts, eventID: e.eventIdentifier,
                             editable: e.calendar.allowsContentModifications && e.calendar.type != .birthday)
            }
            .sorted { $0.start < $1.start }
    }

    /// Holidays, birthdays and other all-day entries of the coming year, first occurrence of each.
    func holidays() -> [(title: String, date: Date)] {
        guard granted else { return [] }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        var seen = Set<String>()
        return fetch(tomorrow, cal.date(byAdding: .year, value: 1, to: tomorrow)!)
            .filter { $0.allDay && !$0.title.contains("°") && seen.insert($0.title).inserted }
            .map { ($0.title, cal.startOfDay(for: $0.start)) }
    }

    // MARK: countdown storage

    private func loadCountdown() {
        let d = UserDefaults.standard
        if let list = d.array(forKey: "countdowns") as? [[String: Any]] {
            countdowns = list.compactMap { item in
                guard let id = item["id"] as? String, let title = item["title"] as? String,
                      let date = item["date"] as? Date, let start = item["start"] as? Date else { return nil }
                return Countdown(id: id, title: title, date: date, start: start)
            }
        } else if let title = d.string(forKey: "countdownTitle"), let date = d.object(forKey: "countdownDate") as? Date {
            // The single countdown of earlier versions.
            countdowns = [Countdown(title: title, date: date, start: d.object(forKey: "countdownStart") as? Date ?? Date())]
            storeCountdowns()
        }
    }

    private func storeCountdowns() {
        UserDefaults.standard.set(countdowns.map { ["id": $0.id, "title": $0.title, "date": $0.date, "start": $0.start] as [String: Any] },
                                  forKey: "countdowns")
    }

    /// Adds a new one or replaces the one with the same id.
    func save(_ c: Countdown) {
        if let i = countdowns.firstIndex(where: { $0.id == c.id }) { countdowns[i] = c } else { countdowns.append(c) }
        storeCountdowns()
    }

    func remove(_ id: String) {
        countdowns.removeAll { $0.id == id }
        storeCountdowns()
    }

    func fillDemo() {
        now = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 13, minute: 20))!
        func at(_ day: Int, _ h: Int, _ m: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
        }
        func ev(_ t: String, _ l: String?, _ d: Int, _ h: Int, _ m: Int, _ c: NSColor, allDay: Bool = false) -> Event {
            Event(title: t, location: l, start: at(d, h, m), end: at(d, h + 1, m), allDay: allDay, color: c)
        }
        events = [
            ev("🌧️ 5°C / 7°C", nil, 22, 0, 0, .systemGreen, allDay: true),
            ev("🎂 Alex's birthday", nil, 22, 0, 0, .systemBlue, allDay: true),
            ev("Design review", "Room 4", 22, 14, 55, .systemOrange),
            ev("Dance class", "City studio", 22, 16, 0, .systemPink),
            ev("Gym", "Sports centre", 22, 18, 40, .systemGreen),
            ev("Take out the recycling", nil, 22, 20, 50, .systemYellow),
            ev("Gym", "Sports centre", 23, 18, 0, .systemGreen),
            ev("Christmas Eve", nil, 24, 0, 0, .systemRed, allDay: true),
            ev("Family dinner", nil, 24, 0, 0, .systemRed, allDay: true),
            ev("Christmas Day", nil, 25, 0, 0, .systemRed, allDay: true),
        ]
        for e in events { dots[cal.startOfDay(for: e.start), default: []].append(e.color) }
        countdowns = [Countdown(title: "New Year", date: at(31, 23, 0), start: at(10, 0, 0))]
        devices = [("laptopcomputer", 80, false), ("airpods.gen3", 100, true), ("airpods.chargingcase.fill", 70, false), ("computermouse.fill", 100, false)]
            .enumerated().map { Device(name: "", icon: $0.element.0, percent: $0.element.1, charging: $0.element.2, order: $0.offset) }
    }
}
