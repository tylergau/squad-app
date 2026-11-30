import SwiftUI
import SquadKit

struct HomeView: View {
    @EnvironmentObject private var store: AvailabilityStore

    var body: some View {
        NavigationStack {
            List {
                Section("Tonight") {
                    let free = store.grid.members(with: .free, at: store.tonight)
                    if free.isEmpty {
                        Text("Nobody has said they're free tonight yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(free.count) of \(store.members.count) free: " + free.map(\.name).joined(separator: ", "))
                    }
                    Button {
                        // Opens the propose flow; wired up with the backend.
                    } label: {
                        Label("Anyone up for something tonight?", systemImage: "sparkles")
                    }
                }

                Section("Best times this week") {
                    let best = store.grid.bestSlots(among: Array(store.allKeys.prefix(21)), limit: 5, minimumFree: 3)
                    if best.isEmpty {
                        Text("No slot has 3 or more people free yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(best, id: \.self) { key in
                        HStack {
                            DayLabel(day: key.day, days: store.days)
                            Text(key.part.label)
                            Spacer()
                            Text("\(store.grid.freeCount(at: key)) free")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Squad")
        }
    }
}
