import SwiftUI
import SquadKit

enum Theme {
    static let accent = Color(red: 1.0, green: 0.353, blue: 0.212) // #ff5a36
    static let blue = Color.blue
    static let purple = Color.purple
    static let green = Color.green

    static func color(for type: RequestType) -> Color {
        switch type {
        case .now: return accent
        case .date: return blue
        case .place: return purple
        }
    }

    static func icon(for type: RequestType) -> String {
        switch type {
        case .now: return "bolt.fill"
        case .date: return "calendar"
        case .place: return "mappin.and.ellipse"
        }
    }

    static func icon(for part: PartOfDay) -> String {
        switch part {
        case .morning: return "sunrise.fill"
        case .afternoon: return "sun.max.fill"
        case .night: return "moon.fill"
        case .anyTime: return "clock.fill"
        }
    }

    static func color(for member: Member) -> Color {
        switch member.name.lowercased() {
        case "tyler": return accent
        case "jess": return Color(red: 0.69, green: 0.32, blue: 0.87)
        case "nick": return .blue
        case "kim": return Color(red: 0.2, green: 0.66, blue: 0.33)
        case "grace": return .orange
        case "josh": return .indigo
        case "andrew": return .pink
        default:
            let extra: [Color] = [.teal, .mint, .brown, .cyan, .yellow]
            let hash = member.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            return extra[hash % extra.count]
        }
    }

    static func color(for answer: NowAnswer) -> Color {
        switch answer {
        case .yes: return .green
        case .maybe: return .orange
        case .out: return .secondary
        }
    }
}

/// The iS mark.
struct LogoMark: View {
    var size: CGFloat = 28

    var body: some View {
        Text("iS")
            .font(.system(size: size * 0.52, weight: .black))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityLabel("iSquad")
    }
}

struct Avatar: View {
    let member: Member
    var size: CGFloat = 32

    var body: some View {
        Text(member.initials)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Theme.color(for: member), in: Circle())
            .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
            .accessibilityLabel(member.name)
    }
}

struct AvatarStack: View {
    let members: [Member]
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(members) { Avatar(member: $0, size: size) }
        }
    }
}

struct TypeIcon: View {
    let type: RequestType
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: Theme.icon(for: type))
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Theme.color(for: type), in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

/// A row of tappable choices, like the prototype's chips.
struct ChipRow: View {
    let options: [String]
    @Binding var selection: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    Button(option) { selection = option }
                        .buttonStyle(ChipStyle(isOn: option == selection))
                }
            }
            .padding(.vertical, 2)
        }
    }
}

struct ChipStyle: ButtonStyle {
    var isOn: Bool
    var tint: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .background(isOn ? tint : Color(.tertiarySystemFill), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct BigButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension SquadStore {
    func dayLabel(_ day: String) -> String {
        guard let date = days.date(forDay: day) else { return day }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    func shortDay(_ day: String) -> String {
        guard let date = days.date(forDay: day) else { return day }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    func slotLabel(_ slot: SlotKey) -> String {
        "\(dayLabel(slot.day)) · \(slot.part.label)"
    }

    func whenLabel(_ when: NowWhen) -> String {
        switch when {
        case .rightNow: return "right now"
        case .tonight: return "tonight"
        case .tomorrow: return "tomorrow night"
        case let .day(day, part): return "\(dayLabel(day)) \(part.label.lowercased())"
        }
    }

    func title(of request: HangoutRequest) -> String {
        if request.type == .now, let when = request.when { return "Anyone free \(whenLabel(when))?" }
        return request.title
    }

    func subtitle(of request: HangoutRequest) -> String {
        let who = name(request.organizerID)
        switch request.type {
        case .date:
            let range = "\(shortDay(request.firstDay ?? "")) – \(shortDay(request.lastDay ?? ""))"
            return "\(who) · \(range) · \(request.answeredIDs.count) of \(request.invitees(in: members).count) answered"
        case .now:
            return "\(who) · \(request.members(answering: .yes, in: members).count) in"
        case .place:
            return "\(who) · \(request.places.count) places · \(request.answeredIDs.count) voted"
        }
    }
}
