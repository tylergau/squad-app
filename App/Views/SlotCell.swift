import SwiftUI
import SquadKit

extension SlotStatus {
    var color: Color {
        switch self {
        case .free: return .green
        case .maybe: return .yellow
        case .busy: return .red
        }
    }

    var label: String {
        switch self {
        case .free: return "Free"
        case .maybe: return "Maybe"
        case .busy: return "Busy"
        }
    }
}

/// One cell in a personal grid. A dashed border marks a private suggestion.
struct SlotCell: View {
    let status: SlotStatus?
    let isSuggestion: Bool

    var body: some View {
        let fill = status?.color.opacity(isSuggestion ? 0.2 : 0.35) ?? Color.secondary.opacity(0.08)
        RoundedRectangle(cornerRadius: 8)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: isSuggestion ? [4] : []))
                    .foregroundStyle(status?.color ?? Color.secondary.opacity(0.3))
            )
            .overlay(
                Text(status?.label ?? "No info")
                    .font(.caption)
                    .foregroundStyle(status == nil ? .secondary : .primary)
            )
            .frame(height: 40)
    }
}

struct DayLabel: View {
    let day: String
    let days: DayFormatter

    var body: some View {
        if let date = days.date(forDay: day) {
            Text(date, format: .dateTime.weekday(.abbreviated).day())
                .font(.subheadline.monospacedDigit())
        } else {
            Text(day)
        }
    }
}
