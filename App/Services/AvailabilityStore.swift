import Foundation
import SquadKit

/// App state for availability. For now it is in memory with sample friends; the next
/// step swaps the shared parts for Firestore. Private calendar suggestions stay local.
@MainActor
final class AvailabilityStore: ObservableObject {
    let me: Member
    @Published private(set) var members: [Member]
    /// Slots visible to the group.
    @Published private(set) var shared: [Slot]
    /// Calendar suggestions for my own grid. Only I can see these until I tap Share.
    @Published private(set) var privateSuggestions: [SlotKey: SlotStatus] = [:]
    @Published var sharingLevel: SharingLevel = .manual

    let days: DayFormatter
    let horizon = 14

    init(me: Member, members: [Member], shared: [Slot], days: DayFormatter = DayFormatter()) {
        self.me = me
        self.members = members
        self.shared = shared
        self.days = days
    }

    var dayStrings: [String] { days.days(from: Date(), count: horizon) }

    var allKeys: [SlotKey] {
        dayStrings.flatMap { day in PartOfDay.allCases.map { SlotKey(day: day, part: $0) } }
    }

    var grid: GroupGrid { GroupGrid(members: members, slots: shared) }

    var partner: Member? {
        guard let id = me.partnerID else { return nil }
        return members.first { $0.id == id && $0.partnerID == me.id }
    }

    var tonight: SlotKey { SlotKey(day: days.dayString(for: Date()), part: .night) }

    func sharedStatus(of memberID: String, at key: SlotKey) -> SlotStatus? {
        shared.first { $0.userID == memberID && $0.key == key }?.status
    }

    /// What to draw in an editable grid: shared value first, then my private suggestion.
    func displayedStatus(of memberID: String, at key: SlotKey) -> (status: SlotStatus?, isSuggestion: Bool) {
        if let s = sharedStatus(of: memberID, at: key) { return (s, false) }
        if memberID == me.id, let s = privateSuggestions[key] { return (s, true) }
        return (nil, false)
    }

    /// Tap on a slot: cycles free → maybe → busy for me or my confirmed partner.
    func cycle(_ key: SlotKey, for owner: Member) {
        guard EditPermission.canEdit(editor: me, owner: owner) else { return }
        let current = displayedStatus(of: owner.id, at: key).status
        let next = current?.next ?? .free
        set(next, at: key, for: owner, source: owner.id == me.id ? .manual : .partner)
    }

    func applyCalendarSuggestions(_ suggestions: [SlotKey: SlotStatus]) {
        switch sharingLevel {
        case .manual:
            return
        case .suggest:
            privateSuggestions = suggestions
        case .auto:
            for (key, status) in suggestions {
                // A slot my partner set wins over a calendar update.
                if let existing = shared.first(where: { $0.userID == me.id && $0.key == key }), existing.source == .partner {
                    continue
                }
                set(status, at: key, for: me, source: .calendar)
            }
        }
    }

    /// Publishes my private suggestions to the group.
    func shareSuggestions() {
        for (key, status) in privateSuggestions {
            set(status, at: key, for: me, source: .calendar)
        }
        privateSuggestions = [:]
    }

    /// Turning sharing off removes everything I've shared.
    func stopSharing() {
        shared.removeAll { $0.userID == me.id }
    }

    private func set(_ status: SlotStatus, at key: SlotKey, for owner: Member, source: SlotSource) {
        shared.removeAll { $0.userID == owner.id && $0.key == key }
        shared.append(Slot(userID: owner.id, key: key, status: status, source: source, setBy: me.id, updatedAt: Date()))
    }
}

extension AvailabilityStore {
    /// Seven people with made-up availability, until the backend is connected.
    static func sample() -> AvailabilityStore {
        let me = Member(id: "me", name: "You", partnerID: "p1")
        let others = [
            Member(id: "p1", name: "Partner", partnerID: "me"),
            Member(id: "f1", name: "Alex", partnerID: "f2"),
            Member(id: "f2", name: "Sam", partnerID: "f1"),
            Member(id: "f3", name: "Jordan", partnerID: "f4"),
            Member(id: "f4", name: "Riley", partnerID: "f3"),
            Member(id: "f5", name: "Casey"),
        ]
        let days = DayFormatter()
        let statuses: [SlotStatus] = [.free, .free, .maybe, .busy]
        var slots: [Slot] = []
        for (d, day) in days.days(from: Date(), count: 14).enumerated() {
            for (p, part) in PartOfDay.allCases.enumerated() {
                for (m, member) in others.enumerated() {
                    let status = statuses[(d * 7 + p * 3 + m * 5) % statuses.count]
                    slots.append(Slot(userID: member.id, key: SlotKey(day: day, part: part), status: status,
                                      source: .manual, setBy: member.id, updatedAt: Date()))
                }
            }
        }
        return AvailabilityStore(me: me, members: [me] + others, shared: slots, days: days)
    }
}
