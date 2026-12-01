import Foundation
import SwiftUI
import SquadKit

/// App state. For now it lives in memory with sample requests, so the app can be tried
/// before the shared backend is connected. Calendar data never goes in here.
@MainActor
final class SquadStore: ObservableObject {
    @Published var members: [Member]
    /// Who is using this phone. Picked in the welcome wizard until sign-in exists.
    @Published var meID: String {
        didSet { UserDefaults.standard.set(meID, forKey: "meID") }
    }
    let days: DayFormatter
    @Published var requests: [HangoutRequest]
    @Published var plans: [ConfirmedPlan]
    @Published private(set) var nudged: Set<String> = []

    init(members: [Member], meID: String, requests: [HangoutRequest], plans: [ConfirmedPlan], days: DayFormatter = DayFormatter()) {
        self.members = members
        self.meID = meID
        self.requests = requests
        self.plans = plans
        self.days = days
    }

    var me: Member { member(meID) ?? members[0] }

    var partner: Member? {
        guard let id = me.partnerID, let p = member(id), p.partnerID == me.id else { return nil }
        return p
    }

    var today: String { days.dayString(for: Date()) }

    func member(_ id: String) -> Member? { members.first { $0.id == id } }

    func name(_ id: String) -> String { id == meID ? "You" : (member(id)?.name ?? "Someone") }

    func request(_ id: String) -> HangoutRequest? { requests.first { $0.id == id } }

    var needsMyAnswer: [HangoutRequest] { requests.filter { $0.needsAnswer(from: meID) } }
    var waitingOnOthers: [HangoutRequest] { requests.filter { $0.status == .open && !$0.needsAnswer(from: meID) } }
    var openRequests: [HangoutRequest] { requests.filter { $0.status == .open } }
    var upcomingPlans: [ConfirmedPlan] { plans.filter { ($0.end ?? $0.start) >= Date() }.sorted { $0.start < $1.start } }

    // MARK: Changes

    func add(_ request: HangoutRequest) {
        requests.insert(request, at: 0)
    }

    func update(_ id: String, _ change: (inout HangoutRequest) -> Void) {
        guard let i = requests.firstIndex(where: { $0.id == id }) else { return }
        change(&requests[i])
    }

    // MARK: The group

    /// Adds someone new, optionally as an existing member's partner.
    @discardableResult
    func addMember(name: String, partnerOf partnerID: String?) -> Member {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        var id = trimmed.lowercased().filter { $0.isLetter || $0.isNumber }
        if id.isEmpty || member(id) != nil { id += "-" + String(UUID().uuidString.prefix(4)).lowercased() }
        let new = Member(id: id, name: trimmed, initials: Roster.initials(for: trimmed, avoiding: members))
        members.append(new)
        if let partnerID { Roster.link(partnerID, new.id, in: &members) }
        return new
    }

    /// Sets my partner, or clears it with nil.
    func setMyPartner(_ partnerID: String?) {
        if let partnerID {
            Roster.link(meID, partnerID, in: &members)
        } else {
            Roster.unlink(meID, in: &members)
        }
    }

    func invitees(of request: HangoutRequest) -> [Member] { request.invitees(in: members) }

    // MARK: Nudges

    func nudge(_ requestID: String) {
        // With the backend this sends one push to each person who hasn't answered.
        nudged.insert(requestID)
    }

    func hasNudged(_ requestID: String) -> Bool { nudged.contains(requestID) }

    /// Locks a request in and returns the plan, ready for Add to Calendar.
    @discardableResult
    func lock(_ requestID: String, slot: SlotKey?, place: PlaceOption?) -> ConfirmedPlan? {
        guard let r = request(requestID), r.canLock(by: meID) else { return nil }
        let chosenSlot: SlotKey
        if let slot {
            chosenSlot = slot
        } else if let when = r.when {
            chosenSlot = when.slot(today: today, days: days)
        } else {
            // A place vote on its own: default to tomorrow night until someone sets a time.
            chosenSlot = SlotKey(day: days.offset(today, by: 1), part: .night)
        }
        let interval = days.eventInterval(for: chosenSlot)
        let going: [String]
        switch r.type {
        case .now: going = members.filter { r.nowAnswers[$0.id] == .yes }.map(\.id)
        case .date: going = r.whoIsFree(at: chosenSlot, in: members).map(\.id)
        case .place: going = place?.voters ?? []
        }
        let title = r.type == .now ? (r.activity == "Anything" ? "Hangout" : r.activity) : r.title
        let plan = ConfirmedPlan(title: title, slot: chosenSlot, start: interval?.start ?? Date(), end: interval?.end,
                                 place: place, goingIDs: Array(Set(going + [meID])))
        update(requestID) { $0.status = .locked }
        plans.insert(plan, at: 0)
        return plan
    }
}

extension SquadStore {
    /// Sample requests, starting from today, so every screen has something to show.
    static func sample() -> SquadStore {
        let days = DayFormatter()
        let today = days.dayString(for: Date())
        let members = Squad.members

        var dinner = HangoutRequest.findDate(id: "holiday-dinner", title: "Holiday dinner", activity: "Dinner",
                                             firstDay: days.offset(today, by: 7), lastDay: days.offset(today, by: 13),
                                             parts: PartOfDay.allCases, organizerID: "grace")
        let asked = dinner.askedSlots(using: days)
        for (n, id) in ["jess", "nick", "kim", "grace"].enumerated() {
            let picks = asked.enumerated().filter { pair in
                pair.element.part == .night ? (pair.offset + n) % 3 != 0 : (pair.offset * 7 + n) % 5 == 0
            }.map { $0.element }
            dinner.setTimes(Set(picks), for: id, using: days)
        }
        dinner.places = [
            PlaceOption(id: "christines", name: "Christine's", subtitle: "Local favorite", address: "", voters: ["jess", "kim"]),
            PlaceOption(id: "crossroads", name: "Crossroads", subtitle: "Local favorite", address: "", voters: ["nick", "grace"]),
            PlaceOption(id: "cancun", name: "Cancun", subtitle: "Local favorite", address: "", voters: ["josh"]),
        ]

        let brunch = HangoutRequest.pickPlace(id: "sunday-brunch", title: "Sunday brunch spot", activity: "Brunch", places: [
            PlaceOption(id: "sunny-side", name: "Sunny Side Cafe", subtitle: "Brunch · $$", address: "60 Oak St", voters: ["grace", "josh", "nick"]),
            PlaceOption(id: "bean-there", name: "Bean There", subtitle: "Coffee · $", address: "4 Main St", voters: ["kim"]),
        ], organizerID: "grace")

        let meID = UserDefaults.standard.string(forKey: "meID") ?? "tyler"
        return SquadStore(members: members, meID: meID, requests: [dinner, brunch], plans: [], days: days)
    }
}
