import Foundation

/// The three parts of a day people share availability for.
public enum PartOfDay: String, CaseIterable, Codable, Identifiable, Sendable {
    case morning
    case afternoon
    case night

    public var id: String { rawValue }

    /// Start and end hour (24h clock, end exclusive). Night runs to midnight.
    public var hours: (start: Int, end: Int) {
        switch self {
        case .morning: return (8, 12)
        case .afternoon: return (12, 17)
        case .night: return (17, 24)
        }
    }

    public var label: String {
        switch self {
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .night: return "Night"
        }
    }
}

public enum SlotStatus: String, Codable, CaseIterable, Sendable {
    case free
    case maybe
    case busy

    /// Order used when someone taps a slot to cycle it.
    public var next: SlotStatus {
        switch self {
        case .free: return .maybe
        case .maybe: return .busy
        case .busy: return .free
        }
    }
}

/// Who or what last set a slot.
public enum SlotSource: String, Codable, Sendable {
    case manual
    case calendar
    case partner
}

/// How a person shares availability. Manual is the default.
public enum SharingLevel: String, Codable, CaseIterable, Sendable {
    /// Tap slots by hand; the app never asks for calendar access.
    case manual
    /// Calendar pre-fills the person's own grid; nothing is shared until they tap Share.
    case suggest
    /// Calendar-derived slots are shared automatically (still only as morning/afternoon/night).
    case auto
}

/// A calendar day plus a part of that day, e.g. 2026-12-04 night.
public struct SlotKey: Hashable, Codable, Comparable, Sendable {
    /// Local calendar day in yyyy-MM-dd form.
    public let day: String
    public let part: PartOfDay

    public init(day: String, part: PartOfDay) {
        self.day = day
        self.part = part
    }

    public static func < (lhs: SlotKey, rhs: SlotKey) -> Bool {
        if lhs.day != rhs.day { return lhs.day < rhs.day }
        let order = PartOfDay.allCases
        return order.firstIndex(of: lhs.part)! < order.firstIndex(of: rhs.part)!
    }
}

/// One person's shared status for one slot.
public struct Slot: Codable, Hashable, Sendable {
    public let userID: String
    public let key: SlotKey
    public var status: SlotStatus
    public var source: SlotSource
    /// The user ID of whoever set it (the person or their partner).
    public var setBy: String
    public var updatedAt: Date

    public init(userID: String, key: SlotKey, status: SlotStatus, source: SlotSource, setBy: String, updatedAt: Date) {
        self.userID = userID
        self.key = key
        self.status = status
        self.source = source
        self.setBy = setBy
        self.updatedAt = updatedAt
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

    /// Start and end of a slot as absolute dates.
    public func interval(for key: SlotKey) -> DateInterval? {
        guard let dayStart = date(forDay: key.day),
              let start = calendar.date(byAdding: .hour, value: key.part.hours.start, to: dayStart),
              let end = calendar.date(byAdding: .hour, value: key.part.hours.end, to: dayStart)
        else { return nil }
        return DateInterval(start: start, end: end)
    }
}
