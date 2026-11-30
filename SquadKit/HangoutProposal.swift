import Foundation

/// The small payload carried in an iMessage bubble's URL. Everyone in the chat can see
/// this URL, so it holds only an ID, a title and candidate slots, never availability.
public struct HangoutProposal: Equatable, Sendable {
    public let id: String
    public var title: String
    public var candidates: [SlotKey]

    public init(id: String = UUID().uuidString, title: String, candidates: [SlotKey]) {
        self.id = id
        self.title = title
        self.candidates = candidates
    }

    public static let urlBase = "https://squad.invalid/hangout"

    public var url: URL {
        var components = URLComponents(string: Self.urlBase)!
        components.queryItems = [
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "title", value: title),
        ] + candidates.map { URLQueryItem(name: "slot", value: "\($0.day)_\($0.part.rawValue)") }
        return components.url!
    }

    public init?(url: URL) {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let id = items.first(where: { $0.name == "id" })?.value,
              let title = items.first(where: { $0.name == "title" })?.value
        else { return nil }
        let slots: [SlotKey] = items.filter { $0.name == "slot" }.compactMap { item in
            guard let value = item.value else { return nil }
            let parts = value.split(separator: "_")
            guard parts.count == 2, let part = PartOfDay(rawValue: String(parts[1])) else { return nil }
            return SlotKey(day: String(parts[0]), part: part)
        }
        self.init(id: id, title: title, candidates: slots)
    }
}
