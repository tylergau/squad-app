import Foundation
import SwiftUI
import SquadKit

/// App state. Until the shared server is connected, it's saved on this phone only,
/// and invite codes only find squads this phone knows about. Calendar data never goes in here.
@MainActor
final class SquadStore: ObservableObject {
    /// Who is using this phone. A random ID until Sign in with Apple exists.
    @Published var meID: String { didSet { save() } }
    @Published var myName: String { didSet { save() } }
    @Published var squads: [Squad] { didSet { save() } }
    @Published var currentSquadID: String? { didSet { save() } }
    let days: DayFormatter
    @Published var requests: [HangoutRequest] { didSet { save() } }
    @Published var plans: [ConfirmedPlan] { didSet { save() } }
    @Published private(set) var nudged: Set<String> = []
    /// Stand-in for the server's code lookup: squads this phone can find by code.
    private var directory: [Squad]
    private let saveURL: URL?

    init(meID: String, myName: String, squads: [Squad], currentSquadID: String?, requests: [HangoutRequest],
         plans: [ConfirmedPlan], directory: [Squad] = [], days: DayFormatter = DayFormatter(), saveURL: URL? = nil) {
        self.meID = meID
        self.myName = myName
        self.squads = squads
        self.currentSquadID = currentSquadID ?? squads.first?.id
        self.requests = requests
        self.plans = plans
        self.directory = directory
        self.days = days
        self.saveURL = saveURL
    }

    // MARK: The current squad

    var squad: Squad? { squads.first { $0.id == currentSquadID } ?? squads.first }

    var squadName: String { squad?.name ?? "iSquad" }

    var members: [Member] { squad?.members ?? [] }

    var me: Member { member(meID) ?? Member(id: meID, name: myName.isEmpty ? "You" : myName) }

    var partner: Member? {
        guard let id = me.partnerID, let p = member(id), p.partnerID == me.id else { return nil }
        return p
    }

    var today: String { days.dayString(for: Date()) }

    func member(_ id: String) -> Member? { members.first { $0.id == id } }

    func name(_ id: String) -> String { id == meID ? "You" : (member(id)?.name ?? "Someone") }

    func request(_ id: String) -> HangoutRequest? { requests.first { $0.id == id } }

    /// Requests in the current squad.
    private var squadRequests: [HangoutRequest] { requests.filter { $0.squadID == squad?.id } }

    var needsMyAnswer: [HangoutRequest] { squadRequests.filter { $0.needsAnswer(from: meID) } }
    var waitingOnOthers: [HangoutRequest] { squadRequests.filter { $0.status == .open && !$0.needsAnswer(from: meID) } }
    var openRequests: [HangoutRequest] { squadRequests.filter { $0.status == .open } }
    var squadPlans: [ConfirmedPlan] { plans.filter { $0.squadID == squad?.id } }
    var upcomingPlans: [ConfirmedPlan] { squadPlans.filter { ($0.end ?? $0.start) >= Date() }.sorted { $0.start < $1.start } }

    /// Open requests waiting on me in other squads, for the switcher badge.
    func waitingCount(in squadID: String) -> Int {
        requests.filter { $0.squadID == squadID && $0.needsAnswer(from: meID) }.count
    }

    // MARK: Changes

    func add(_ request: HangoutRequest) {
        var r = request
        if r.squadID.isEmpty { r.squadID = squad?.id ?? "" }
        requests.insert(r, at: 0)
    }

    func update(_ id: String, _ change: (inout HangoutRequest) -> Void) {
        guard let i = requests.firstIndex(where: { $0.id == id }) else { return }
        change(&requests[i])
    }

    private func updateSquad(_ id: String?, _ change: (inout Squad) -> Void) {
        guard let i = squads.firstIndex(where: { $0.id == id }) else { return }
        change(&squads[i])
        directory.removeAll { $0.id == squads[i].id }
        directory.append(squads[i])
    }

    /// Everyone I share a squad with, once each, for picking a partner.
    /// My partner in any squad, for Settings. `partner` is only someone in the current squad.
    var partnerAnywhere: Member? {
        for s in squads {
            if let mine = s.member(meID), let id = mine.partnerID, let p = s.member(id), p.partnerID == meID { return p }
        }
        return nil
    }

    var people: [Member] {
        var seen = Set<String>([meID])
        return squads.flatMap(\.members).filter { seen.insert($0.id).inserted }
    }

    func renameSquad(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != squad?.name else { return }
        updateSquad(squad?.id) { $0.name = trimmed }
    }

    /// Changes the current squad's "What" choices.
    func setActivities(_ activities: [String]) {
        updateSquad(squad?.id) { $0.activities = activities }
    }

    // MARK: Profile

    func setMyName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        myName = trimmed
        for squad in squads {
            updateSquad(squad.id) { s in
                guard let i = s.members.firstIndex(where: { $0.id == meID }) else { return }
                s.members[i].name = trimmed
                let others = s.members.filter { $0.id != meID }
                s.members[i].initials = Roster.initials(for: trimmed, avoiding: others)
            }
        }
    }

    /// Sets my partner, or clears it with nil. It applies in every squad we're both in.
    func setMyPartner(_ partnerID: String?) {
        for squad in squads where squad.contains(meID) {
            updateSquad(squad.id) { s in
                if let partnerID, s.contains(partnerID) {
                    Roster.link(meID, partnerID, in: &s.members)
                } else {
                    Roster.unlink(meID, in: &s.members)
                }
            }
        }
    }

    // MARK: Squads

    func switchTo(_ squadID: String) { currentSquadID = squadID }

    @discardableResult
    func createSquad(name: String) -> Squad {
        var code = InviteCode.generate()
        while directory.contains(where: { $0.code == code }) { code = InviteCode.generate() }
        let squad = Squad.create(name: name, creator: Member(id: meID, name: myName), code: code)
        squads.append(squad)
        directory.append(squad)
        currentSquadID = squad.id
        return squad
    }

    /// Finds a squad by code. With the server, this asks the server.
    func lookup(code input: String) -> Squad? {
        guard let code = InviteCode.normalize(input) else { return nil }
        return squads.first { $0.code == code } ?? directory.first { $0.code == code }
    }

    /// Whether I'm already in the squad with this code. Opening it again never needs Pro.
    func isMember(code input: String) -> Bool {
        guard let code = InviteCode.normalize(input) else { return false }
        return squads.contains { $0.code == code }
    }

    enum JoinError: Error { case badCode, notFound }

    /// Joins the squad with this code and switches to it.
    @discardableResult
    func joinSquad(code input: String) -> Result<Squad, JoinError> {
        guard InviteCode.normalize(input) != nil else { return .failure(.badCode) }
        guard var squad = lookup(code: input) else { return .failure(.notFound) }
        if squads.contains(where: { $0.id == squad.id }) {
            currentSquadID = squad.id
            return .success(squad)
        }
        let result = squad.join(as: Member(id: meID, name: myName))
        if case let .tookPlaceOf(oldID) = result {
            for i in requests.indices where requests[i].squadID == squad.id {
                requests[i].replaceMember(oldID, with: meID)
            }
        }
        squads.append(squad)
        directory.removeAll { $0.id == squad.id }
        directory.append(squad)
        currentSquadID = squad.id
        return .success(squad)
    }

    func leaveSquad(_ squadID: String) {
        if let s = squads.first(where: { $0.id == squadID }) {
            var left = s
            left.leave(meID)
            directory.removeAll { $0.id == squadID }
            directory.append(left)
        }
        squads.removeAll { $0.id == squadID }
        if currentSquadID == squadID { currentSquadID = squads.first?.id }
    }

    /// Adds someone to the current squad by name, before they've joined.
    @discardableResult
    func addMember(name: String, partnerOf partnerID: String?) -> Member? {
        var added: Member?
        updateSquad(squad?.id) { added = $0.addPlaceholder(name: name, partnerOf: partnerID) }
        return added
    }

    func invitees(of request: HangoutRequest) -> [Member] { request.invitees(in: members) }

    // MARK: Saving

    private struct Saved: Codable {
        var meID: String
        var myName: String
        var squads: [Squad]
        var currentSquadID: String?
        var requests: [HangoutRequest]
        var plans: [ConfirmedPlan]
        var directory: [Squad]
    }

    private func save() {
        guard let saveURL else { return }
        let saved = Saved(meID: meID, myName: myName, squads: squads, currentSquadID: currentSquadID,
                          requests: requests, plans: plans, directory: directory)
        if let data = try? JSONEncoder().encode(saved) {
            try? data.write(to: saveURL, options: .atomic)
        }
    }

    static var defaultSaveURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("squads.json")
    }

    /// What's saved on this phone, or nil the first time.
    static func loadSaved(days: DayFormatter = DayFormatter()) -> SquadStore? {
        guard let url = defaultSaveURL, let data = try? Data(contentsOf: url),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        // Squads saved before codes became twelve characters get a new code.
        func upgraded(_ squads: [Squad]) -> [Squad] {
            squads.map { squad in
                var s = squad
                if s.code.count != InviteCode.length {
                    s.code = s.id == SampleSquad.id ? SampleSquad.code : InviteCode.generate()
                }
                return s
            }
        }
        let squads = upgraded(saved.squads)
        let directory = upgraded(saved.directory).map { d in squads.first { $0.id == d.id } ?? d }
        return SquadStore(meID: saved.meID, myName: saved.myName, squads: squads, currentSquadID: saved.currentSquadID,
                          requests: saved.requests, plans: saved.plans, directory: directory, days: days, saveURL: url)
    }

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
                                 place: place, goingIDs: Array(Set(going + [meID])), squadID: r.squadID)
        update(requestID) { $0.status = .locked }
        plans.insert(plan, at: 0)
        return plan
    }
}

extension SquadStore {
    /// Opens the app: what's saved on this phone, or a fresh start.
    /// Screenshot runs (`-onboarded YES|NO`) always use sample data and never save.
    static func launch() -> SquadStore {
        let args = ProcessInfo.processInfo.arguments
        let screenshotRun = args.contains("-onboarded") || args.contains("-startScreen")
        if !screenshotRun, let saved = loadSaved() { return saved }
        let onboarded = UserDefaults.standard.bool(forKey: "onboarded")
        if onboarded {
            // Screenshots, or someone who set up the earlier version: they're Tyler in The Squad.
            return sample(save: !screenshotRun)
        }
        // First launch: no squads yet. The sample squad can be joined with its code.
        let store = sample(save: !screenshotRun)
        let squad = SampleSquad.squad(me: nil)
        store.directory = [squad]
        store.squads = []
        store.currentSquadID = nil
        store.meID = UUID().uuidString.lowercased()
        store.myName = ""
        return store
    }

    /// Sample requests in The Squad, starting from today, so every screen has something to show.
    static func sample(save: Bool = false) -> SquadStore {
        let days = DayFormatter()
        let today = days.dayString(for: Date())
        let squad = SampleSquad.squad(me: "tyler")

        var dinner = HangoutRequest.findDate(id: "holiday-dinner", title: "Holiday dinner", activity: "Dinner",
                                             firstDay: days.offset(today, by: 7), lastDay: days.offset(today, by: 13),
                                             parts: PartOfDay.specific, organizerID: "grace")
        dinner.squadID = squad.id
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

        var brunch = HangoutRequest.pickPlace(id: "sunday-brunch", title: "Sunday brunch spot", activity: "Brunch", places: [
            PlaceOption(id: "sunny-side", name: "Sunny Side Cafe", subtitle: "Brunch · $$", address: "60 Oak St", voters: ["grace", "josh", "nick"]),
            PlaceOption(id: "bean-there", name: "Bean There", subtitle: "Coffee · $", address: "4 Main St", voters: ["kim"]),
        ], organizerID: "grace")
        brunch.squadID = squad.id

        let store = SquadStore(meID: "tyler", myName: "Tyler", squads: [squad], currentSquadID: squad.id,
                               requests: [dinner, brunch], plans: [], directory: [squad], days: days,
                               saveURL: save ? defaultSaveURL : nil)
        return store
    }
}
