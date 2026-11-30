import Foundation

public struct Member: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    /// Linked partner, set only once both people confirm.
    public var partnerID: String?

    public init(id: String, name: String, partnerID: String? = nil) {
        self.id = id
        self.name = name
        self.partnerID = partnerID
    }
}

/// Group-wide view of shared slots.
public struct GroupGrid: Sendable {
    public let members: [Member]
    private let slots: [SlotKey: [String: SlotStatus]]

    public init(members: [Member], slots: [Slot]) {
        self.members = members
        var table: [SlotKey: [String: SlotStatus]] = [:]
        for slot in slots {
            table[slot.key, default: [:]][slot.userID] = slot.status
        }
        self.slots = table
    }

    /// Status per member for a slot; nil means that person hasn't shared anything.
    public func status(of memberID: String, at key: SlotKey) -> SlotStatus? {
        slots[key]?[memberID]
    }

    public func members(with status: SlotStatus, at key: SlotKey) -> [Member] {
        members.filter { self.status(of: $0.id, at: key) == status }
    }

    public func freeCount(at key: SlotKey) -> Int {
        members(with: .free, at: key).count
    }

    /// Slots ranked by how many people are free (then maybe), earliest first on ties.
    public func bestSlots(among keys: [SlotKey], limit: Int = 5, minimumFree: Int = 2) -> [SlotKey] {
        keys
            .filter { freeCount(at: $0) >= minimumFree }
            .sorted { a, b in
                let fa = freeCount(at: a), fb = freeCount(at: b)
                if fa != fb { return fa > fb }
                let ma = members(with: .maybe, at: a).count, mb = members(with: .maybe, at: b).count
                if ma != mb { return ma > mb }
                return a < b
            }
            .prefix(limit)
            .map { $0 }
    }
}

public enum EditPermission {
    /// A person can edit their own slots, and their confirmed partner's.
    public static func canEdit(editor: Member, owner: Member) -> Bool {
        if editor.id == owner.id { return true }
        return editor.partnerID == owner.id && owner.partnerID == editor.id
    }
}
