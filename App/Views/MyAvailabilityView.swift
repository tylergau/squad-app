import SwiftUI
import SquadKit

/// My own 14-day grid (or my partner's). Calendar suggestions show dashed and are
/// visible only to me until I tap Share.
struct MyAvailabilityView: View {
    @EnvironmentObject private var store: AvailabilityStore
    @State private var editingPartner = false
    @State private var calendarError: String?
    private let calendar = CalendarService()

    private var owner: Member {
        editingPartner ? (store.partner ?? store.me) : store.me
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let partner = store.partner {
                        Picker("Whose grid", selection: $editingPartner) {
                            Text("Mine").tag(false)
                            Text(partner.name).tag(true)
                        }
                        .pickerStyle(.segmented)
                    }

                    if !editingPartner {
                        sharingControls
                    }

                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        GridRow {
                            Text("")
                            ForEach(PartOfDay.allCases) { part in
                                Text(part.label).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        ForEach(store.dayStrings, id: \.self) { day in
                            GridRow {
                                DayLabel(day: day, days: store.days)
                                    .gridColumnAlignment(.leading)
                                ForEach(PartOfDay.allCases) { part in
                                    let key = SlotKey(day: day, part: part)
                                    let shown = store.displayedStatus(of: owner.id, at: key)
                                    Button {
                                        store.cycle(key, for: owner)
                                    } label: {
                                        SlotCell(status: shown.status, isSuggestion: shown.isSuggestion)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(editingPartner ? "\(owner.name)'s availability" : "My availability")
        }
    }

    @ViewBuilder
    private var sharingControls: some View {
        Picker("Sharing", selection: $store.sharingLevel) {
            Text("Manual").tag(SharingLevel.manual)
            Text("Suggest").tag(SharingLevel.suggest)
            Text("Auto").tag(SharingLevel.auto)
        }
        .pickerStyle(.segmented)

        switch store.sharingLevel {
        case .manual:
            Text("Tap a slot to set it. Squad never reads your calendar.")
                .font(.footnote).foregroundStyle(.secondary)
        case .suggest:
            Text("Your calendar fills in dashed suggestions only you can see. Tap Share to show them to the group.")
                .font(.footnote).foregroundStyle(.secondary)
        case .auto:
            Text("Your calendar keeps your slots up to date. The group sees only morning, afternoon or night, never your events.")
                .font(.footnote).foregroundStyle(.secondary)
        }

        if store.sharingLevel != .manual {
            HStack {
                Button("Read my calendar") { Task { await readCalendar() } }
                if !store.privateSuggestions.isEmpty {
                    Button("Share") { store.shareSuggestions() }
                        .buttonStyle(.borderedProminent)
                }
            }
            if let calendarError {
                Text(calendarError).font(.footnote).foregroundStyle(.red)
            }
        }
    }

    private func readCalendar() async {
        do {
            if !calendar.hasFullAccess {
                guard try await calendar.requestAccess() else {
                    calendarError = "Calendar access is off. You can turn it on in Settings."
                    return
                }
            }
            let days = store.dayStrings
            guard let first = days.first.flatMap(store.days.date(forDay:)),
                  let lastDay = days.last.flatMap(store.days.date(forDay:)),
                  let end = store.days.calendar.date(byAdding: .day, value: 1, to: lastDay)
            else { return }
            let events = calendar.intervals(from: first, to: end)
            let suggestions = SlotSuggester(days: store.days).suggestions(for: events, dayStrings: days)
            store.applyCalendarSuggestions(suggestions)
            calendarError = nil
        } catch {
            calendarError = error.localizedDescription
        }
    }
}
