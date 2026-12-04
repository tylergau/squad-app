import Foundation

/// A group of people who plan together. Anyone can be in one or many squads.
/// People join with the squad's invite code.
public struct Squad: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    /// Twelve case-sensitive characters from `InviteCode.alphabet`, stored without dashes.
    public var code: String
    public var members: [Member]
    public let createdBy: String
    // Optional so squads saved before this existed still load.
    private var activitiesSetting: [String]?

    /// The "What" choices for this squad. Starts as `Squad.presetActivities`; anyone can edit it.
    public var activities: [String] {
        get { activitiesSetting ?? Squad.presetActivities }
        set {
            var seen = Set<String>()
            activitiesSetting = newValue
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.lowercased() != "anything" && seen.insert($0.lowercased()).inserted }
        }
    }

    public static let presetActivities = ["Dinner", "Drinks", "Brunch", "Coffee", "Game night", "Walk", "Hike", "Weekend trip"]

    /// Choices shown when asking: "Anything" first, except for a place vote, which needs a kind of place.
    public func activityChoices(includeAnything: Bool) -> [String] {
        let list = activities
        if includeAnything || list.isEmpty { return ["Anything"] + list }
        return list
    }

    public init(id: String = UUID().uuidString, name: String, code: String, members: [Member], createdBy: String) {
        self.id = id
        self.name = name
        self.code = code
        self.members = members
        self.createdBy = createdBy
    }

    /// A new squad with just its creator in it.
    public static func create(name: String, creator: Member, code: String = InviteCode.generate()) -> Squad {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var me = creator
        me.isPlaceholder = false
        me.partnerID = nil
        return Squad(name: trimmed.isEmpty ? "My squad" : trimmed, code: code, members: [me], createdBy: creator.id)
    }

    public var displayCode: String { InviteCode.display(code) }

    /// Opens iSquad on the Join screen with the code filled in.
    public var inviteURL: URL { InviteCode.url(for: code) }

    /// What gets sent when you share an invite.
    public var inviteMessage: String {
        "Join \(name) on iSquad so we can plan hangouts. Code: \(displayCode)"
    }

    public func member(_ id: String) -> Member? { members.first { $0.id == id } }

    public func contains(_ memberID: String) -> Bool { members.contains { $0.id == memberID } }

    /// Adds someone by name before they've joined, optionally as an existing member's partner.
    @discardableResult
    public mutating func addPlaceholder(name: String, id: String = UUID().uuidString, partnerOf partnerID: String? = nil) -> Member {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = Member(id: id, name: trimmed, initials: Roster.initials(for: trimmed, avoiding: members), isPlaceholder: true)
        members.append(new)
        if let partnerID { Roster.link(partnerID, new.id, in: &members) }
        return new
    }

    /// Adds me to the squad. If someone added a placeholder with my name, I take their place
    /// (and their partner link), and the placeholder's old ID is returned so answers can move over.
    public mutating func join(as me: Member) -> JoinResult {
        if contains(me.id) { return .alreadyMember }
        let wanted = me.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let i = members.firstIndex(where: { $0.isPlaceholder && $0.name.lowercased() == wanted }) {
            let oldID = members[i].id
            members[i] = Member(id: me.id, name: me.name, initials: members[i].initials,
                                partnerID: members[i].partnerID, isPlaceholder: false)
            for j in members.indices where members[j].partnerID == oldID { members[j].partnerID = me.id }
            return .tookPlaceOf(oldID)
        }
        var mine = me
        mine.isPlaceholder = false
        mine.partnerID = nil
        mine.initials = Roster.initials(for: me.name, avoiding: members)
        members.append(mine)
        return .added
    }

    public mutating func leave(_ memberID: String) {
        Roster.unlink(memberID, in: &members)
        members.removeAll { $0.id == memberID }
    }

    public enum JoinResult: Equatable, Sendable {
        case added
        case alreadyMember
        case tookPlaceOf(String)
    }
}

/// Invite codes like `Tk7q-Xm2B-r9Hd`: twelve case-sensitive letters and numbers in groups of four.
/// No 0, O, o, 1, I or l, so nothing is ambiguous.
public enum InviteCode {
    public static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789")
    public static let length = 12
    public static let groupSize = 4

    public static func generate() -> String {
        var rng = SystemRandomNumberGenerator()
        return generate(using: &rng)
    }

    public static func generate<R: RandomNumberGenerator>(using rng: inout R) -> String {
        String((0..<length).map { _ in alphabet.randomElement(using: &rng)! })
    }

    /// Turns whatever someone typed or pasted ("TheS-quad-7777", "TheS quad 7777", a full invite link) into a code, or nil.
    /// Case matters: "thes-quad-7777" is a different code.
    public static func normalize(_ input: String) -> String? {
        var text = input
        if let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)), let code = code(from: url) {
            text = code
        }
        return clean(text)
    }

    private static func clean(_ text: String) -> String? {
        let cleaned = text.filter { $0.isLetter || $0.isNumber }
        guard cleaned.count == length, cleaned.allSatisfy({ alphabet.contains($0) }) else { return nil }
        return String(cleaned)
    }

    /// "TheSquad7777" → "TheS-quad-7777".
    public static func display(_ code: String) -> String {
        guard code.count == length else { return code }
        let chars = Array(code)
        return stride(from: 0, to: length, by: groupSize)
            .map { String(chars[$0..<min($0 + groupSize, length)]) }
            .joined(separator: "-")
    }

    public static func url(for code: String) -> URL {
        URL(string: "isquad://join/\(code)")!
    }

    /// The code in an `isquad://join/CODE` link.
    public static func code(from url: URL) -> String? {
        guard url.scheme == "isquad", url.host == "join" else { return nil }
        return clean(url.lastPathComponent)
    }
}

public extension HangoutRequest {
    /// Moves everything a placeholder answered, voted or organized over to the person who took their place.
    mutating func replaceMember(_ oldID: String, with newID: String) {
        inviteeIDs = inviteeIDs.map { $0 == oldID ? newID : $0 }
        if let a = nowAnswers.removeValue(forKey: oldID) { nowAnswers[newID] = a }
        if let t = times.removeValue(forKey: oldID) { times[newID] = t }
        for i in places.indices {
            places[i].voters = places[i].voters.map { $0 == oldID ? newID : $0 }
        }
        if organizerID == oldID { organizerID = newID }
    }
}

/// Sample people and a sample squad, for screenshots and trying the app before the server exists.
public enum SampleSquad {
    public static let code = "TheSquad7777"
    public static let id = "the-squad"
    public static let name = "The Squad"

    /// Partners: Nick and Jess, Grace and Josh, Tyler and Andrew. Everyone but `me` hasn't joined yet.
    public static func members(me: String? = "tyler") -> [Member] {
        [
            Member(id: "tyler", name: "Tyler", partnerID: "andrew"),
            Member(id: "jess", name: "Jess", initials: "Je", partnerID: "nick"),
            Member(id: "nick", name: "Nick", partnerID: "jess"),
            Member(id: "kim", name: "Kim"),
            Member(id: "grace", name: "Grace", partnerID: "josh"),
            Member(id: "josh", name: "Josh", initials: "Jo", partnerID: "grace"),
            Member(id: "andrew", name: "Andrew", partnerID: "tyler"),
        ].map { m in
            var m = m
            m.isPlaceholder = m.id != me
            return m
        }
    }

    public static func squad(me: String? = "tyler") -> Squad {
        Squad(id: id, name: name, code: code, members: members(me: me), createdBy: "grace")
    }
}
