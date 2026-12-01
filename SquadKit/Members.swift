import Foundation

public struct Member: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    /// Two letters shown in the avatar when the first letter alone is ambiguous (Jess, Josh).
    public var initials: String
    /// Linked partner. Partners can fill in each other's times.
    public var partnerID: String?
    /// Added by name before they've joined. The first person to join with the same name takes their place.
    public var isPlaceholder: Bool

    public init(id: String, name: String, initials: String? = nil, partnerID: String? = nil, isPlaceholder: Bool = false) {
        self.id = id
        self.name = name
        self.initials = initials ?? String(name.prefix(1))
        self.partnerID = partnerID
        self.isPlaceholder = isPlaceholder
    }

    private enum CodingKeys: String, CodingKey { case id, name, initials, partnerID, isPlaceholder }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        initials = try c.decodeIfPresent(String.self, forKey: .initials) ?? String(name.prefix(1))
        partnerID = try c.decodeIfPresent(String.self, forKey: .partnerID)
        isPlaceholder = try c.decodeIfPresent(Bool.self, forKey: .isPlaceholder) ?? false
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
