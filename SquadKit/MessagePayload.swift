import Foundation

/// What an iMessage bubble carries in its URL. Everyone in the chat can read this URL,
/// so it holds the question and the in/maybe/out answers only, never anyone's calendar.
///
/// Answers are keyed by the anonymous per-device ID Messages gives each participant,
/// so a bubble can show counts ("3 in, 1 maybe") without the app knowing who is who.
public struct MessagePayload: Equatable, Sendable {
    public var requestID: String
    public var type: RequestType
    public var title: String
    public var subtitle: String
    public var answers: [String: NowAnswer]

    public init(requestID: String = UUID().uuidString, type: RequestType, title: String, subtitle: String = "", answers: [String: NowAnswer] = [:]) {
        self.requestID = requestID
        self.type = type
        self.title = title
        self.subtitle = subtitle
        self.answers = answers
    }

    public static let base = "https://isquad.invalid/r"

    public var url: URL {
        var components = URLComponents(string: Self.base)!
        var items = [
            URLQueryItem(name: "id", value: requestID),
            URLQueryItem(name: "type", value: type.rawValue),
            URLQueryItem(name: "title", value: title),
        ]
        if !subtitle.isEmpty { items.append(URLQueryItem(name: "sub", value: subtitle)) }
        items += answers.keys.sorted().map { URLQueryItem(name: "a", value: "\($0):\(answers[$0]!.rawValue)") }
        components.queryItems = items
        return components.url!
    }

    public init?(url: URL) {
        guard url.absoluteString.hasPrefix(Self.base),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let id = items.first(where: { $0.name == "id" })?.value,
              let typeRaw = items.first(where: { $0.name == "type" })?.value,
              let type = RequestType(rawValue: typeRaw),
              let title = items.first(where: { $0.name == "title" })?.value
        else { return nil }
        var answers: [String: NowAnswer] = [:]
        for item in items where item.name == "a" {
            let parts = (item.value ?? "").split(separator: ":", maxSplits: 1).map(String.init)
            if parts.count == 2, let answer = NowAnswer(rawValue: parts[1]) { answers[parts[0]] = answer }
        }
        self.init(requestID: id, type: type, title: title,
                  subtitle: items.first(where: { $0.name == "sub" })?.value ?? "", answers: answers)
    }

    public func count(_ answer: NowAnswer) -> Int {
        answers.values.filter { $0 == answer }.count
    }

    /// e.g. "3 in · 1 maybe · 0 out"
    public var tally: String {
        NowAnswer.allCases.map { "\(count($0)) \($0.label.lowercased())" }.joined(separator: " · ")
    }
}
