import SwiftUI
import SquadKit

/// 14 days down, morning / afternoon / night across, shaded by how many are free.
struct GroupGridView: View {
    @EnvironmentObject private var store: AvailabilityStore
    @State private var selected: SlotKey?

    var body: some View {
        NavigationStack {
            ScrollView {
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
                                let free = store.grid.freeCount(at: key)
                                Button {
                                    selected = key
                                } label: {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.green.opacity(Double(free) / Double(max(store.members.count, 1))))
                                        .overlay(Text("\(free)").font(.callout.monospacedDigit()))
                                        .frame(height: 40)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Group")
            .sheet(item: $selected) { key in
                SlotDetailView(key: key)
                    .presentationDetents([.medium])
            }
        }
    }
}

extension SlotKey: Identifiable {
    public var id: String { "\(day)_\(part.rawValue)" }
}

struct SlotDetailView: View {
    @EnvironmentObject private var store: AvailabilityStore
    let key: SlotKey

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.members) { member in
                    HStack {
                        Text(member.name)
                        Spacer()
                        let status = store.grid.status(of: member.id, at: key)
                        Text(status?.label ?? "No info")
                            .foregroundStyle(status?.color ?? Color.secondary)
                    }
                }
                Button("Propose a hangout here") {
                    // Wired up with the backend and the iMessage extension.
                }
            }
            .navigationTitle(key.part.label)
        }
    }
}
