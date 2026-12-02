import EventKit
import EventKitUI
import SwiftUI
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

    /// Free slots for a "Find a date" request, from this phone's calendar.
    func freeSlots(for request: HangoutRequest, days: DayFormatter) async throws -> Set<SlotKey> {
        if !hasFullAccess {
            guard try await requestAccess() else { throw CalendarError.noAccess }
        }
        let range = request.days(using: days)
        guard let first = range.first.flatMap(days.date(forDay:)),
              let lastDay = range.last.flatMap(days.date(forDay:)),
              let end = days.calendar.date(byAdding: .day, value: 1, to: lastDay)
        else { return [] }
        let events = intervals(from: first, to: end)
        return SlotSuggester(days: days).freeSlots(for: request, events: events)
    }
}

enum CalendarError: LocalizedError {
    case noAccess

    var errorDescription: String? {
        "Calendar access is off. You can turn it on in Settings."
    }
}

/// Apple's own Add Event sheet. Needs no calendar permission, and the person picks the calendar.
struct AddToCalendarSheet: UIViewControllerRepresentable {
    let plan: ConfirmedPlan
    let onDone: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = plan.title
        event.startDate = plan.start
        event.endDate = plan.end ?? plan.start.addingTimeInterval(2 * 3600)
        event.isAllDay = plan.slot.part == .anyTime
        if let place = plan.place {
            event.location = place.address.isEmpty ? place.name : "\(place.name), \(place.address)"
            event.url = place.mapsURL
        }
        event.addAlarm(EKAlarm(relativeOffset: -3600))
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let onDone: () -> Void
        init(onDone: @escaping () -> Void) { self.onDone = onDone }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            onDone()
        }
    }
}
