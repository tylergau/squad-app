import EventKit
import SquadKit

/// Reads the calendar on this phone only. Events are reduced to start, end and
/// busy/tentative before they leave this type; titles, places and notes are never kept.
final class CalendarService {
    private let store = EKEventStore()

    var hasFullAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    func requestAccess() async throws -> Bool {
        try await store.requestFullAccessToEvents()
    }

    func intervals(from start: Date, to end: Date) -> [CalendarInterval] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map { event in
            let availability: CalendarInterval.Availability
            switch event.availability {
            case .free: availability = .free
            case .tentative: availability = .tentative
            default: availability = .busy
            }
            return CalendarInterval(start: event.startDate, end: event.endDate,
                                    availability: availability, isAllDay: event.isAllDay)
        }
    }
}
