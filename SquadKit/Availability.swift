import Foundation

/// The parts of a day people pick from. "Any time" means the whole day works.
public enum PartOfDay: Int, CaseIterable, Codable, Identifiable, Sendable {
    case morning = 0
    case afternoon = 1
    case night = 2
    case anyTime = 3

    /// Morning, afternoon and night, without Any time.
    public static let specific: [PartOfDay] = [.morning, .afternoon, .night]

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .night: return "Night"
        case .anyTime: return "Any time"
        }
    }

    /// Window used to read the calendar for this part of the day (24h clock, end exclusive).
    public var calendarWindow: (start: Int, end: Int) {
        switch self {
        case .morning: return (8, 12)
        case .afternoon: return (12, 17)
        case .night: return (17, 24)
        case .anyTime: return (8, 24)
        }
    }

    /// Default start and end hour for a hangout locked into this part of the day.
    public var eventHours: (start: Int, end: Int) {
        switch self {
        case .morning: return (10, 12)
        case .afternoon: return (14, 17)
        case .night: return (19, 22)
        // A whole-day plan; Add to Calendar makes it an all-day event.
        case .anyTime: return (0, 24)
        }
    }
}

/// What the calendar says about one slot. Only ever shown to the phone's owner.
public enum SlotStatus: String, Codable, CaseIterable, Sendable {
    case free
    case maybe
    case busy
}

/// A calendar day plus a part of that day, e.g. 2026-12-04 night.
public struct SlotKey: Hashable, Codable, Comparable, Sendable, Identifiable {
    /// Local calendar day in yyyy-MM-dd form.
    public let day: String
    public let part: PartOfDay

    public init(day: String, part: PartOfDay) {
        self.day = day
        self.part = part
    }

    public var id: String { "\(day)_\(part.rawValue)" }

    public static func < (lhs: SlotKey, rhs: SlotKey) -> Bool {
        if lhs.day != rhs.day { return lhs.day < rhs.day }
        return lhs.part.rawValue < rhs.part.rawValue
    }
}

/// Day helpers that always work in the given calendar's time zone.
public struct DayFormatter: Sendable {
    public let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func dayString(for date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func date(forDay day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// The next `count` days starting with the day containing `start`.
    public func days(from start: Date, count: Int) -> [String] {
        let first = calendar.startOfDay(for: start)
        return (0..<count).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: first).map(dayString(for:))
        }
    }

    /// Every day from `first` to `last`, inclusive. Empty if `last` is before `first`.
    public func days(from first: String, through last: String) -> [String] {
        guard let start = date(forDay: first), let end = date(forDay: last), start <= end else { return [] }
        var result: [String] = []
        var cursor = start
        while cursor <= end && result.count < 366 {
            result.append(dayString(for: cursor))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    public func isWeekend(_ day: String) -> Bool {
        guard let date = date(forDay: day) else { return false }
        return calendar.isDateInWeekend(date)
    }

    public func offset(_ day: String, by days: Int) -> String {
        guard let date = date(forDay: day), let moved = calendar.date(byAdding: .day, value: days, to: date) else { return day }
        return dayString(for: moved)
    }

    /// Calendar-reading window of a slot, as absolute dates.
    public func calendarInterval(for key: SlotKey) -> DateInterval? {
        interval(for: key, hours: key.part.calendarWindow)
    }

    /// Default hangout time for a slot, as absolute dates.
    public func eventInterval(for key: SlotKey) -> DateInterval? {
        interval(for: key, hours: key.part.eventHours)
    }

    private func interval(for key: SlotKey, hours: (start: Int, end: Int)) -> DateInterval? {
        guard let dayStart = date(forDay: key.day),
              let start = calendar.date(byAdding: .hour, value: hours.start, to: dayStart),
              let end = calendar.date(byAdding: .hour, value: hours.end, to: dayStart)
        else { return nil }
        return DateInterval(start: start, end: end)
    }
}
