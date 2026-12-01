import Foundation

public struct Member: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    /// Two letters shown in the avatar when the first letter alone is ambiguous (Jess, Josh).
    public var initials: String
    /// Linked partner. Partners can fill in each other's times.
    public var partnerID: String?

    public init(id: String, name: String, initials: String? = nil, partnerID: String? = nil) {
        self.id = id
        self.name = name
        self.initials = initials ?? String(name.prefix(1))
        self.partnerID = partnerID
    }
}

public enum EditPermission {
    /// A person can answer for themselves and for their partner, when both sides are linked.
    public static func canAnswer(as owner: Member, editor: Member) -> Bool {
        if editor.id == owner.id { return true }
        return editor.partnerID == owner.id && owner.partnerID == editor.id
    }
}

public enum Roster {
    /// Links two people as partners, unlinking anyone either was linked to before.
    public static func link(_ a: String, _ b: String, in members: inout [Member]) {
        guard a != b else { return }
        for i in members.indices where [a, b].contains(members[i].partnerID ?? "") || [a, b].contains(members[i].id) {
            members[i].partnerID = nil
        }
        for i in members.indices {
            if members[i].id == a { members[i].partnerID = b }
            if members[i].id == b { members[i].partnerID = a }
        }
    }

    public static func unlink(_ a: String, in members: inout [Member]) {
        for i in members.indices where members[i].id == a || members[i].partnerID == a {
            members[i].partnerID = nil
        }
    }

    /// Initials that don't clash with anyone already in the group.
    public static func initials(for name: String, avoiding members: [Member]) -> String {
        let one = String(name.prefix(1)).uppercased()
        if !members.contains(where: { $0.initials == one }) { return one }
        return String(name.prefix(2))
    }
}

public enum Squad {
    /// The group. Partners: Nick and Jess, Grace and Josh, Tyler and Andrew.
    public static let members: [Member] = [
        Member(id: "tyler", name: "Tyler", partnerID: "andrew"),
        Member(id: "jess", name: "Jess", initials: "Je", partnerID: "nick"),
        Member(id: "nick", name: "Nick", partnerID: "jess"),
        Member(id: "kim", name: "Kim"),
        Member(id: "grace", name: "Grace", partnerID: "josh"),
        Member(id: "josh", name: "Josh", initials: "Jo", partnerID: "grace"),
        Member(id: "andrew", name: "Andrew", partnerID: "tyler"),
    ]

    public static let groupName = "The Squad"
}
