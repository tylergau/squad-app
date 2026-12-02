import Foundation

public enum RequestType: String, Codable, CaseIterable, Sendable {
    /// "Anyone free?": a quick ask for now, tonight, tomorrow or a picked day.
    case now
    /// "Find a date": the requester sets a range and parts of the day; everyone taps their times.
    case date
    /// "Pick a place": a vote on places from Apple Maps.
    case place

    public var title: String {
        switch self {
        case .now: return "Anyone free?"
        case .date: return "Find a date"
        case .place: return "Pick a place"
        }
    }
}

public enum NowAnswer: String, Codable, CaseIterable, Sendable {
    case yes = "in"
    case maybe
    case out

    public var label: String {
        switch self {
        case .yes: return "In"
        case .maybe: return "Maybe"
        case .out: return "Out"
        }
    }
}

/// When an "Anyone free?" request is about.
public enum NowWhen: Codable, Hashable, Sendable {
    case rightNow
    case tonight
    case tomorrow
    case day(String, PartOfDay)

    /// The slot it refers to, given today's day string.
    public func slot(today: String, days: DayFormatter) -> SlotKey {
        switch self {
        case .rightNow:
            let hour = days.calendar.component(.hour, from: Date())
            let part: PartOfDay = hour < 12 ? .morning : (hour < 17 ? .afternoon : .night)
            return SlotKey(day: today, part: part)
        case .tonight: return SlotKey(day: today, part: .night)
        case .tomorrow: return SlotKey(day: days.offset(today, by: 1), part: .night)
        case let .day(day, part): return SlotKey(day: day, part: part)
        }
    }
}

/// A place from Apple Maps that people can vote for.
public struct PlaceOption: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var subtitle: String
    public var address: String
    public var voters: [String]

    public init(id: String = UUID().uuidString, name: String, subtitle: String, address: String, voters: [String] = []) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.address = address
        self.voters = voters
    }

    /// Opens Apple Maps on this place.
    public var mapsURL: URL {
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [URLQueryItem(name: "q", value: address.isEmpty ? name : "\(name), \(address)")]
        return components.url!
    }
}

/// How a request handles where to go.
public enum PlaceMode: String, Codable, CaseIterable, Sendable {
    /// No place yet.
    case notYet
    /// The organizer picked the place.
    case set
    /// People vote on places.
    case vote
}

public enum RequestStatus: Codable, Hashable, Sendable {
    case open
    case locked
}

public struct HangoutRequest: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let type: RequestType
    public var title: String
    public var activity: String
    public var note: String
    public var organizerID: String
    /// The squad it belongs to.
    public var squadID: String = ""
    public var status: RequestStatus = .open
    /// Who it's sent to, organizer included. Empty means the whole group.
    public var inviteeIDs: [String] = []

    // Anyone free?
    public var when: NowWhen?
    public var nowAnswers: [String: NowAnswer] = [:]

    // Find a date. An empty set means "I can't make any of these".
    public var firstDay: String?
    public var lastDay: String?
    public var parts: [PartOfDay] = []
    public var times: [String: Set<SlotKey>] = [:]

    // Place vote, on its own or attached to either of the above.
    public var places: [PlaceOption] = []
    // Optional so requests saved before these settings existed still load.
    private var placeModeSetting: PlaceMode?
    private var suggestionsSetting: Bool?

    /// Set place, vote, or nothing yet. A "Pick a place" request always votes.
    public var placeMode: PlaceMode {
        get {
            if type == .place { return .vote }
            return placeModeSetting ?? (places.isEmpty ? PlaceMode.notYet : .vote)
        }
        set { placeModeSetting = newValue }
    }

    /// Whether people other than the organizer can add places to the vote.
    public var allowsPlaceSuggestions: Bool {
        get { suggestionsSetting ?? true }
        set { suggestionsSetting = newValue }
    }

    public init(id: String = UUID().uuidString, type: RequestType, title: String, activity: String, note: String = "", organizerID: String) {
        self.id = id
        self.type = type
        self.title = title
        self.activity = activity
        self.note = note
        self.organizerID = organizerID
    }

    public static func anyoneFree(id: String = UUID().uuidString, when: NowWhen, activity: String, note: String = "", organizerID: String) -> HangoutRequest {
        var r = HangoutRequest(id: id, type: .now, title: "Anyone free?", activity: activity, note: note, organizerID: organizerID)
        r.when = when
        // Whoever asks is in; they can change it like anyone else.
        r.nowAnswers[organizerID] = .yes
        return r
    }

    public static func findDate(id: String = UUID().uuidString, title: String, activity: String, firstDay: String, lastDay: String,
                                parts: [PartOfDay], organizerID: String) -> HangoutRequest {
        var r = HangoutRequest(id: id, type: .date, title: title, activity: activity, organizerID: organizerID)
        r.firstDay = firstDay
        r.lastDay = lastDay
        r.parts = parts.sorted { $0.rawValue < $1.rawValue }
        return r
    }

    public static func pickPlace(id: String = UUID().uuidString, title: String, activity: String, places: [PlaceOption], organizerID: String) -> HangoutRequest {
        var r = HangoutRequest(id: id, type: .place, title: title, activity: activity, organizerID: organizerID)
        r.places = places
        return r
    }

    // MARK: Answers

    /// Everyone who has answered the main question (times, in/maybe/out, or a place vote).
    public var answeredIDs: Set<String> {
        switch type {
        case .now: return Set(nowAnswers.keys)
        case .date: return Set(times.keys)
        case .place: return Set(places.flatMap(\.voters))
        }
    }

    public func hasAnswered(_ memberID: String) -> Bool { answeredIDs.contains(memberID) }

    /// The people this request went to: a sub-group, or everyone.
    public func invitees(in members: [Member]) -> [Member] {
        inviteeIDs.isEmpty ? members : members.filter { inviteeIDs.contains($0.id) }
    }

    public func isInvited(_ memberID: String) -> Bool {
        inviteeIDs.isEmpty || inviteeIDs.contains(memberID) || memberID == organizerID
    }

    /// People to nudge: invitees other than the organizer who haven't answered an open request.
    public func quietMembers(in members: [Member]) -> [Member] {
        guard status == .open else { return [] }
        let answered = answeredIDs
        return invitees(in: members).filter { $0.id != organizerID && !answered.contains($0.id) }
    }

    public func needsAnswer(from memberID: String) -> Bool {
        status == .open && isInvited(memberID) && !hasAnswered(memberID)
    }

    public func members(answering answer: NowAnswer, in members: [Member]) -> [Member] {
        members.filter { nowAnswers[$0.id] == answer }
    }

    public mutating func answer(_ answer: NowAnswer, as memberID: String) {
        nowAnswers[memberID] = answer
    }

    // MARK: Find a date

    public func days(using formatter: DayFormatter) -> [String] {
        guard let first = firstDay, let last = lastDay else { return [] }
        return formatter.days(from: first, through: last)
    }

    /// All slots people were asked about.
    public func askedSlots(using formatter: DayFormatter) -> [SlotKey] {
        days(using: formatter).flatMap { day in parts.map { SlotKey(day: day, part: $0) } }
    }

    public mutating func setTimes(_ slots: Set<SlotKey>, for memberID: String, using formatter: DayFormatter) {
        let asked = Set(askedSlots(using: formatter))
        times[memberID] = slots.intersection(asked)
    }

    /// Someone who picked Any time on a day is free for every part of that day too.
    public static func isFree(_ picked: Set<SlotKey>, at slot: SlotKey) -> Bool {
        picked.contains(slot) || (slot.part != .anyTime && picked.contains(SlotKey(day: slot.day, part: .anyTime)))
    }

    public func freeCount(at slot: SlotKey) -> Int {
        times.values.filter { Self.isFree($0, at: slot) }.count
    }

    public func whoIsFree(at slot: SlotKey, in members: [Member]) -> [Member] {
        members.filter { member in
            guard let picked = times[member.id] else { return false }
            return Self.isFree(picked, at: slot)
        }
    }

    /// The best slots so far: most people free, earliest first on ties.
    public func bestSlots(limit: Int = 3) -> [SlotKey] {
        var candidates = Set<SlotKey>()
        for slots in times.values {
            for slot in slots {
                candidates.insert(slot)
                if slot.part == .anyTime {
                    for part in parts where part != .anyTime { candidates.insert(SlotKey(day: slot.day, part: part)) }
                }
            }
        }
        var counts: [SlotKey: Int] = [:]
        for slot in candidates { counts[slot] = freeCount(at: slot) }
        return counts.keys
            .sorted { a, b in counts[a]! != counts[b]! ? counts[a]! > counts[b]! : a < b }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: Places

    public mutating func toggleVote(placeID: String, memberID: String) {
        guard let i = places.firstIndex(where: { $0.id == placeID }) else { return }
        if let v = places[i].voters.firstIndex(of: memberID) {
            places[i].voters.remove(at: v)
        } else {
            places[i].voters.append(memberID)
        }
    }

    public mutating func addPlace(_ place: PlaceOption) {
        guard !places.contains(where: { $0.name == place.name && $0.address == place.address }) else { return }
        places.append(place)
    }

    public func canSuggestPlace(_ memberID: String) -> Bool {
        status == .open && placeMode == .vote && (allowsPlaceSuggestions || memberID == organizerID)
    }

    /// Where it's happening: the set place, or the vote's leader.
    public var chosenPlace: PlaceOption? {
        switch placeMode {
        case .notYet: return nil
        case .set: return places.first
        case .vote: return topPlace
        }
    }

    /// The place with the most votes, earliest added on ties.
    public var topPlace: PlaceOption? {
        places.enumerated().max { a, b in
            a.element.voters.count != b.element.voters.count ? a.element.voters.count < b.element.voters.count : a.offset > b.offset
        }?.element
    }

    /// Only the person who started a request locks it in.
    public func canLock(by memberID: String) -> Bool {
        status == .open && memberID == organizerID
    }
}

/// Quick fills on the time picker.
public enum QuickFill: CaseIterable, Sendable {
    case everyNight
    case weekends
    case all
    case clear

    public var label: String {
        switch self {
        case .everyNight: return "Every night"
        case .weekends: return "Weekends"
        case .all: return "All"
        case .clear: return "Clear"
        }
    }

    public func slots(for request: HangoutRequest, using formatter: DayFormatter) -> Set<SlotKey> {
        let asked = request.askedSlots(using: formatter)
        switch self {
        case .everyNight: return Set(asked.filter { $0.part == .night })
        case .weekends: return Set(asked.filter { formatter.isWeekend($0.day) })
        case .all: return Set(asked)
        case .clear: return []
        }
    }

    /// Hides fills that would pick nothing, like Every night when nights weren't asked about.
    public func applies(to request: HangoutRequest) -> Bool {
        switch self {
        case .everyNight: return request.parts.contains(.night)
        default: return true
        }
    }
}

/// Free slots according to the phone's own calendar. Stays on the phone.
public extension SlotSuggester {
    func freeSlots(for request: HangoutRequest, events: [CalendarInterval]) -> Set<SlotKey> {
        let asked = request.askedSlots(using: days)
        let statuses = suggestions(for: events, dayStrings: request.days(using: days))
        return Set(asked.filter { statuses[$0] == .free })
    }
}

/// A plan someone locked in.
public struct ConfirmedPlan: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var title: String
    public var slot: SlotKey
    public var start: Date
    public var end: Date?
    public var place: PlaceOption?
    public var goingIDs: [String]
    public var squadID: String

    public init(id: String = UUID().uuidString, title: String, slot: SlotKey, start: Date, end: Date?, place: PlaceOption?,
                goingIDs: [String], squadID: String = "") {
        self.id = id
        self.squadID = squadID
        self.title = title
        self.slot = slot
        self.start = start
        self.end = end
        self.place = place
        self.goingIDs = goingIDs
    }
}
