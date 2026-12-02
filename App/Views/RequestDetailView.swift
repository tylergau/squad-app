import SwiftUI
import SquadKit

struct RequestDetailView: View {
    @EnvironmentObject private var store: SquadStore
    let requestID: String
    @State private var selectedSlot: SlotKey?
    @State private var showingPicker = false
    @State private var lockedPlan: ConfirmedPlan?
    @State private var showingPlaceSearch = false
    @State private var newPlaces: [PlaceOption] = []

    var body: some View {
        Group {
            if let request = store.request(requestID) {
                List {
                    header(request)
                    switch request.type {
                    case .now: nowSections(request)
                    case .date: dateSections(request)
                    case .place: EmptyView()
                    }
                    switch request.placeMode {
                    case .vote: placeVoteSection(request)
                    case .set: setPlaceSection(request)
                    case .notYet: EmptyView()
                    }
                    nudgeSection(request)
                    lockSection(request)
                }
                .navigationTitle(request.type.title)
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showingPicker) {
                    TimePickerView(requestID: requestID)
                }
                .sheet(item: $lockedPlan) { plan in
                    LockedView(plan: plan)
                }
                .sheet(isPresented: $showingPlaceSearch, onDismiss: addNewPlaces) {
                    PlaceSearchView(selected: $newPlaces)
                }
                .onAppear {
                    if request.type == .date, UserDefaults.standard.string(forKey: "startScreen") == "pick" {
                        showingPicker = true
                    }
                }
            } else {
                Text("This request is gone.").foregroundStyle(.secondary)
            }
        }
    }

    private func addNewPlaces() {
        store.update(requestID) { r in newPlaces.forEach { r.addPlace($0) } }
        newPlaces = []
    }

    // MARK: Header

    private func header(_ r: HangoutRequest) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(store.name(r.organizerID)) asked · \(r.activity)")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text(store.title(of: r)).font(.title.bold())
                if r.type == .date, let first = r.firstDay, let last = r.lastDay {
                    Text("\(store.dayLabel(first)) – \(store.dayLabel(last)) · \(r.parts.map { $0.label.lowercased() }.joined(separator: ", "))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if !r.inviteeIDs.isEmpty {
                    HStack(spacing: 8) {
                        AvatarStack(members: store.invitees(of: r), size: 20)
                        Text("Just \(store.invitees(of: r).count) people").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if !r.note.isEmpty { Text(r.note) }
                if r.status == .locked {
                    Label("Locked in", systemImage: "checkmark.seal.fill").foregroundStyle(.green).font(.subheadline.weight(.semibold))
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        }
    }

    // MARK: Anyone free?

    @ViewBuilder private func nowSections(_ r: HangoutRequest) -> some View {
        Section("You're…") {
            HStack(spacing: 10) {
                ForEach(NowAnswer.allCases, id: \.self) { answer in
                    Button(answer.label) {
                        store.update(requestID) { $0.answer(answer, as: store.meID) }
                    }
                    .buttonStyle(ChipStyle(isOn: r.nowAnswers[store.meID] == answer, tint: Theme.color(for: answer)))
                    .frame(maxWidth: .infinity)
                }
            }
            .disabled(r.status != .open)
        }
        Section {
            ForEach(NowAnswer.allCases, id: \.self) { answer in
                let people = r.members(answering: answer, in: store.invitees(of: r))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(answer.label) · \(people.count)").font(.body.weight(.semibold)).foregroundStyle(Theme.color(for: answer))
                        Text(people.isEmpty ? "Nobody yet" : people.map { store.name($0.id) }.joined(separator: ", "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    AvatarStack(members: people, size: 22)
                }
            }
        }
    }

    // MARK: Find a date

    @ViewBuilder private func dateSections(_ r: HangoutRequest) -> some View {
        let mine = r.times[store.meID]
        Section {
            if let mine {
                Button { showingPicker = true } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Your times").foregroundStyle(.primary)
                            Text(mine.isEmpty ? "You can't make any" : "\(mine.count) picked").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("Edit").foregroundStyle(Theme.accent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("When are you free?").font(.headline)
                    Text("Takes about ten seconds.").font(.subheadline).foregroundStyle(.secondary)
                    Button("Add your times") { showingPicker = true }
                        .buttonStyle(BigButtonStyle(tint: Theme.blue))
                        .padding(.top, 8)
                }
                .padding(.vertical, 4)
            }
        }
        .disabled(r.status != .open)

        let best = r.bestSlots()
        if !best.isEmpty {
            Section("Best options") {
                ForEach(best) { slot in
                    let free = r.whoIsFree(at: slot, in: store.members)
                    Button { selectedSlot = slot } label: {
                        HStack {
                            Image(systemName: (selectedSlot ?? best.first) == slot ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(Theme.blue)
                            VStack(alignment: .leading) {
                                Text(store.slotLabel(slot)).foregroundStyle(.primary)
                                Text("\(free.count) of \(store.invitees(of: r).count) free").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            AvatarStack(members: free, size: 22)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        Section {
            HeatGrid(request: r, selected: Binding(get: { selectedSlot ?? best.first }, set: { selectedSlot = $0 }))
        } header: {
            Text("Everyone's times")
        } footer: {
            let slot = selectedSlot ?? best.first
            if let slot {
                Text("\(store.slotLabel(slot)): " + r.whoIsFree(at: slot, in: store.members).map { store.name($0.id) }.joined(separator: ", "))
            } else {
                Text("\(r.answeredIDs.count) of \(store.invitees(of: r).count) answered. Tap any cell to see who's free.")
            }
        }
    }

    // MARK: Places

    private func placeVoteSection(_ r: HangoutRequest) -> some View {
        Section {
            ForEach(r.places) { place in
                let isOn = place.voters.contains(store.meID)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button {
                            store.update(requestID) { $0.toggleVote(placeID: place.id, memberID: store.meID) }
                        } label: {
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isOn ? Theme.purple : .secondary)
                        }
                        .buttonStyle(.borderless)
                        .disabled(r.status != .open)
                        PlaceLabel(place: place)
                        Text("\(place.voters.count)").font(.headline.monospacedDigit())
                    }
                    ProgressView(value: Double(place.voters.count), total: Double(max(store.invitees(of: r).count, 1)))
                        .tint(Theme.purple)
                    if !place.voters.isEmpty {
                        AvatarStack(members: store.members.filter { place.voters.contains($0.id) }, size: 20)
                    }
                }
            }
            if r.canSuggestPlace(store.meID) {
                Button {
                    showingPlaceSearch = true
                } label: {
                    Label(r.places.isEmpty ? "Suggest a place" : "Suggest another place", systemImage: "plus")
                }
            }
        } header: {
            Text(r.type == .place ? "Places · tap every place you'd go" : "Where? · vote")
        } footer: {
            if r.status == .open && !r.allowsPlaceSuggestions {
                Text(r.organizerID == store.meID ? "Only you can add places." : "Choose from these places.")
            }
        }
    }

    private func setPlaceSection(_ r: HangoutRequest) -> some View {
        Section("Where") {
            ForEach(r.places.prefix(1)) { PlaceLabel(place: $0) }
        }
    }

    // MARK: Nudge

    @ViewBuilder private func nudgeSection(_ r: HangoutRequest) -> some View {
        let quiet = r.quietMembers(in: store.members)
        if !quiet.isEmpty {
            Section("Haven't answered · \(quiet.count)") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(quiet.map(\.name).joined(separator: ", "))
                        Text(store.hasNudged(r.id) ? "Nudged. They get one private reminder." : "Only these people get a reminder.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if store.hasNudged(r.id) {
                        Text("Nudged").foregroundStyle(.secondary)
                    } else {
                        Button("Nudge") { store.nudge(r.id) }
                            .buttonStyle(ChipStyle(isOn: true, tint: Theme.accent))
                    }
                }
            }
        }
    }

    // MARK: Lock it in

    @ViewBuilder private func lockSection(_ r: HangoutRequest) -> some View {
        if r.status == .open {
            let slot = r.type == .date ? (selectedSlot ?? r.bestSlots().first) : nil
            let label: String? = {
                switch r.type {
                case .now: return r.when.map { "It's on: lock in \(store.whenLabel($0))" }
                case .date: return slot.map { "Lock in \(store.slotLabel($0))" }
                case .place: return r.chosenPlace.map { "Go with \($0.name)" }
                }
            }()
            if let label {
                Section {
                    Button(label) {
                        lockedPlan = store.lock(requestID, slot: slot, place: r.chosenPlace)
                    }
                    .buttonStyle(BigButtonStyle(tint: Theme.color(for: r.type)))
                    .disabled(!r.canLock(by: store.meID))
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    Text(r.canLock(by: store.meID) ? "You started it, so you lock it in." : "Only \(store.name(r.organizerID)) can lock this in.")
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Days down, parts of the day across, each cell shaded by how many are free.
struct HeatGrid: View {
    @EnvironmentObject private var store: SquadStore
    let request: HangoutRequest
    @Binding var selected: SlotKey?

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Text("")
                ForEach(request.parts) { Text($0.label).font(.caption).foregroundStyle(.secondary) }
            }
            ForEach(request.days(using: store.days), id: \.self) { day in
                GridRow {
                    Text(store.dayLabel(day)).font(.caption).gridColumnAlignment(.leading)
                    ForEach(request.parts) { part in
                        let slot = SlotKey(day: day, part: part)
                        if request.parts.contains(part) {
                            let n = request.freeCount(at: slot)
                            Button { selected = slot } label: {
                                Text("\(n)")
                                    .font(.callout.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(n >= 4 ? Color.white : Color.primary)
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(n == 0 ? Color(.tertiarySystemFill) : Theme.green.opacity(0.15 + 0.85 * Double(n) / Double(max(store.invitees(of: request).count, 1))),
                                                in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected == slot ? Color.primary : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(store.slotLabel(slot)), \(n) free")
                        } else {
                            Color.clear.frame(height: 34)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// "It's on" plus Apple's Add to Calendar sheet.
struct LockedView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    let plan: ConfirmedPlan
    @State private var addingToCalendar = false
    @State private var added = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(.green)
                        Text("It's on").font(.largeTitle.bold())
                        Text(plan.title).font(.headline)
                        Text([store.slotLabel(plan.slot), plan.slot.part == .anyTime ? nil : plan.start.formatted(date: .omitted, time: .shortened), plan.place?.name]
                            .compactMap { $0 }.joined(separator: " · "))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    Button {
                        addingToCalendar = true
                    } label: {
                        Label(added ? "Added to your calendar" : "Add to Calendar", systemImage: added ? "checkmark" : "calendar.badge.plus")
                    }
                    .disabled(added)
                    Label("Group chat updated", systemImage: "message")
                    Label("Everyone else gets their own Add to Calendar button", systemImage: "person.2")
                } footer: {
                    Text("Going: " + plan.goingIDs.compactMap { store.member($0)?.name }.joined(separator: ", "))
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .sheet(isPresented: $addingToCalendar) {
                AddToCalendarSheet(plan: plan) {
                    addingToCalendar = false
                    added = true
                }
                .ignoresSafeArea()
            }
        }
    }
}
