import SwiftUI

/// One reminder of a new event: so long before its start, or when it is time to drive there.
enum Reminder: Hashable {
    case offset(TimeInterval)   // seconds relative to the start
    case leave
    case custom(TimeInterval)   // an all-day alarm at a time set elsewhere: written back exactly

    /// Six, or fewer where the screen is too low for the form to hold them.
    static var most: Int {
        let height = NSScreen.main?.visibleFrame.height ?? 1000
        return min(6, max(1, Int((height - 615) / 34)))
    }
    /// Spare time on top of the drive.
    static let spare: TimeInterval = 300

    private static let timed: [TimeInterval] = [0, -300, -600, -900, -1800, -3600, -7200, -10800, -14400,
                                                -21600, -43200, -86400, -172800, -604800]
    // 9:00 on the day, one day, two days and a week before.
    private static let wholeDay: [TimeInterval] = [32400, -54000, -140400, -572400]
    private static let wholeDayTitles = ["9:00 that day", "9:00 the day before", "9:00 two days before",
                                         "9:00 a week before"]

    static func choices(allDay: Bool) -> [Reminder] {
        (allDay ? wholeDay : timed).map { Reminder.offset($0) }
    }

    /// An existing all-day alarm as one of the choices when the clock shows 9:00 then (a clock change may have
    /// shifted the seconds); any other time is kept exactly.
    static func loaded(_ s: TimeInterval, allDay: Bool, start: Date, calendar: Calendar = .current) -> Reminder {
        guard allDay else { return .offset(s) }
        let at = calendar.dateComponents([.hour, .minute], from: start.addingTimeInterval(s))
        guard at.hour == 9, at.minute == 0 else { return .custom(s) }
        return .offset(wholeDay.first { abs($0 - s) <= 3600 } ?? s)
    }

    static func isWholeDayChoice(_ s: TimeInterval) -> Bool { wholeDay.contains(s) }

    /// The alarm of an all-day event: 9:00 by the clock, also when the clocks change in between.
    static func wholeDayOffset(_ s: TimeInterval, start: Date, calendar: Calendar = .current) -> TimeInterval {
        let days = Int(((9 * 3600 - s) / 86400).rounded())
        guard let day = calendar.date(byAdding: .day, value: -days, to: start),
              let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) else { return s }
        return nine.timeIntervalSince(start)
    }

    func title(allDay: Bool) -> String {
        let s: TimeInterval
        switch self {
        case .leave: return "Time to leave"
        case .custom(let c):
            // Counted from the midnight that starts the day.
            let days = max(0, Int((-c / 86400).rounded(.up))), clock = Int(c + Double(days) * 86400)
            let time = String(format: "%d:%02d", clock / 3600, clock % 3600 / 60)
            return days == 0 ? "\(time) that day" : days == 1 ? "\(time) the day before" : "\(time), \(days) days before"
        case .offset(let o): s = o
        }
        if allDay {
            if let i = Self.wholeDay.firstIndex(of: s) { return Self.wholeDayTitles[i] }
        }
        let before = Int(-s)
        switch before {
        case ..<0: return "\(-before / 60) min after the start"
        case 0: return "At start"
        case ..<3600: return "\(before / 60) min before"
        case ..<86400: return "\(before / 3600) h before"
        case 86400: return "1 day before"
        case 604800: return "1 week before"
        default: return "\(before / 86400) days before"
        }
    }
}
