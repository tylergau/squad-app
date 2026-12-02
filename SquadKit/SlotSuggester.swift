import Foundation

/// A calendar event reduced to what the suggester needs. Built from EKEvent on device;
/// titles and other details are dropped before this point and never leave the phone.
public struct CalendarInterval: Sendable, Equatable {
    public enum Availability: Sendable, Equatable {
        case busy
        case tentative
        case free
    }

    public let start: Date
    public let end: Date
    public let availability: Availability
    public let isAllDay: Bool

    public init(start: Date, end: Date, availability: Availability, isAllDay: Bool = false) {
        self.start = start
        self.end = end
        self.availability = availability
        self.isAllDay = isAllDay
    }
}

/// Turns calendar events into private slot suggestions for the person's own grid.
///
/// Rule: a slot is busy when Busy events cover at least `threshold` of it, maybe when
/// Tentative (or Busy plus Tentative) events do, and free otherwise. All-day events are
/// ignored unless `includeAllDay` is set.
public struct SlotSuggester: Sendable {
    public var threshold: TimeInterval
    public var includeAllDay: Bool
    public let days: DayFormatter

    public init(threshold: TimeInterval = 3600, includeAllDay: Bool = false, days: DayFormatter = DayFormatter()) {
        self.threshold = threshold
        self.includeAllDay = includeAllDay
        self.days = days
    }

    public func suggestions(for events: [CalendarInterval], dayStrings: [String]) -> [SlotKey: SlotStatus] {
        let relevant = events.filter { $0.availability != .free && (includeAllDay || !$0.isAllDay) }
        var result: [SlotKey: SlotStatus] = [:]
        for day in dayStrings {
            for part in PartOfDay.specific {
                let key = SlotKey(day: day, part: part)
                guard let slot = days.calendarInterval(for: key) else { continue }
                let busy = coveredDuration(of: slot, by: relevant.filter { $0.availability == .busy })
                let any = coveredDuration(of: slot, by: relevant)
                if busy >= threshold {
                    result[key] = .busy
                } else if any >= threshold {
                    result[key] = .maybe
                } else {
                    result[key] = .free
                }
            }
            // Any time: free only if the whole day is free, busy only if all of it is.
            let parts = PartOfDay.specific.compactMap { result[SlotKey(day: day, part: $0)] }
            if !parts.isEmpty {
                let any: SlotStatus = parts.allSatisfy { $0 == .free } ? .free : (parts.allSatisfy { $0 == .busy } ? .busy : .maybe)
                result[SlotKey(day: day, part: .anyTime)] = any
            }
        }
        return result
    }

    /// Total time inside `slot` covered by at least one event (overlaps counted once).
    func coveredDuration(of slot: DateInterval, by events: [CalendarInterval]) -> TimeInterval {
        let clipped: [(Date, Date)] = events.compactMap { event in
            let s = max(event.start, slot.start)
            let e = min(event.end, slot.end)
            return s < e ? (s, e) : nil
        }.sorted { $0.0 < $1.0 }

        var total: TimeInterval = 0
        var current: (Date, Date)?
        for piece in clipped {
            if let c = current, piece.0 <= c.1 {
                current = (c.0, max(c.1, piece.1))
            } else {
                if let c = current { total += c.1.timeIntervalSince(c.0) }
                current = piece
            }
        }
        if let c = current { total += c.1.timeIntervalSince(c.0) }
        return total
    }
}
