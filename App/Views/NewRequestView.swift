import SwiftUI
import SquadKit

/// Composer for all three request types, matching the prototype.
struct NewRequestView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    let kind: Composer
    let onSent: (String) -> Void

    // Anyone free?
    enum WhenChoice: String, CaseIterable { case now = "Right now", tonight = "Tonight", tomorrow = "Tomorrow", day = "Pick a day" }
    @State private var whenChoice: WhenChoice = .tonight
    @State private var pickedDay = Calendar.current.date(byAdding: .day, value: 2, to: Date()) ?? Date()
    @State private var pickedPart: PartOfDay = .night
    @State private var note = ""

    // Find a date
    @State private var firstDate = Date()
    @State private var lastDate = Calendar.current.date(byAdding: .day, value: 6, to: Date()) ?? Date()
    @State private var parts: Set<PartOfDay> = [.night]

    // Shared
    @State private var activity = ""
    @State private var title = ""
    @State private var places: [PlaceOption] = []
    @State private var showingPlaceSearch = false
    @State private var placeMode: PlaceMode = .notYet
    @State private var allowSuggestions = true
    @State private var sendToEveryone = true
    @State private var recipients: Set<String> = []

    private var activities: [String] {
        switch kind {
        case .now: return ["Anything", "Drinks", "Dinner", "Walk", "Games"]
        case .date: return ["Dinner", "Drinks", "Game night", "Hike", "Weekend trip", "Anything"]
        case .place: return ["Dinner", "Drinks", "Brunch", "Coffee", "Outdoors"]
        }
    }

    private var navTitle: String {
        switch kind {
        case .now: return RequestType.now.title
        case .date: return RequestType.date.title
        case .place: return RequestType.place.title
        }
    }

    private var canSend: Bool {
        if !sendToEveryone && recipients.isEmpty { return false }
        switch effectivePlaceMode {
        case .notYet: break
        case .set: if places.count != 1 { return false }
        case .vote: if places.count < 2 { return false }
        }
        switch kind {
        case .now, .place: return true
        case .date: return !parts.isEmpty && store.days.dayString(for: lastDate) >= store.days.dayString(for: firstDate)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                switch kind {
                case .now: nowSections
                case .date: dateSections
                case .place: placeSections
                }
                placeSection
                Section {
                    Toggle(isOn: $sendToEveryone) {
                        HStack(spacing: 12) {
                            Image(systemName: "message.fill")
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Color.green, in: RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading) {
                                Text(store.squadName).font(.body.weight(.semibold))
                                Text("Everyone · \(store.members.count) people").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !sendToEveryone {
                        ForEach(store.members.filter { $0.id != store.meID }) { member in
                            let isOn = recipients.contains(member.id)
                            Button {
                                if isOn { recipients.remove(member.id) } else { recipients.insert(member.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    Avatar(member: member, size: 28)
                                    Text(member.name).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isOn ? Theme.accent : .secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Send to")
                } footer: {
                    if !sendToEveryone {
                        Text(recipients.isEmpty ? "Pick at least one person." : "Only these \(recipients.count + 1) people (you included) see it and get nudges.")
                    }
                }
            }
            .navigationTitle(navTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Send", action: send).disabled(!canSend).bold() }
            }
            .sheet(isPresented: $showingPlaceSearch) {
                PlaceSearchView(selected: $places)
            }
            .onAppear { if activity.isEmpty { activity = activities[0] } }
        }
    }

    // MARK: Sections

    @ViewBuilder private var nowSections: some View {
        Section("When") {
            Picker("When", selection: $whenChoice) {
                ForEach(WhenChoice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if whenChoice == .day {
                DatePicker("Day", selection: $pickedDay, in: Date()..., displayedComponents: .date)
                Picker("Part of day", selection: $pickedPart) {
                    ForEach(PartOfDay.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
        Section {
            ChipRow(options: activities, selection: $activity)
            TextField("Add a note, e.g. Cancun?", text: $note)
        } header: {
            Text("Doing what")
        } footer: {
            Text("People answer In, Maybe or Out.")
        }
    }

    @ViewBuilder private var dateSections: some View {
        Section("What") {
            ChipRow(options: activities, selection: $activity)
            TextField("Name it, e.g. Holiday dinner", text: $title)
        }
        Section {
            HStack(spacing: 6) {
                presetButton("This weekend", start: upcomingSaturday(offset: -1), length: 3)
                presetButton("Next week", start: nextMonday(), length: 7)
                presetButton("2 weeks", start: Date(), length: 14)
            }
            DatePicker("From", selection: $firstDate, in: Date()..., displayedComponents: .date)
            DatePicker("To", selection: $lastDate, in: firstDate..., displayedComponents: .date)
        } header: {
            Text("Which dates?")
        }
        Section {
            HStack(spacing: 8) {
                ForEach(PartOfDay.allCases) { part in
                    let isOn = parts.contains(part)
                    Button {
                        if isOn { parts.remove(part) } else { parts.insert(part) }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: Theme.icon(for: part))
                            Text(part.label).font(.caption.weight(.semibold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Theme.blue : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        } header: {
            Text("Which parts of the day?")
        } footer: {
            Text("Everyone taps the ones they're free for. You'll fill yours in too.")
        }
    }

    @ViewBuilder private var placeSections: some View {
        Section("What for") {
            ChipRow(options: activities, selection: $activity)
            TextField("Where should we go?", text: $title)
        }
    }

    /// "Pick a place" is always a vote; the others choose.
    private var effectivePlaceMode: PlaceMode { kind == .place ? .vote : placeMode }

    @ViewBuilder private var placeSection: some View {
        let mode = effectivePlaceMode
        Section {
            if kind != .place {
                Picker("Where", selection: $placeMode) {
                    Text("Not Sure").tag(PlaceMode.notYet)
                    Text("Here!").tag(PlaceMode.set)
                    Text("Let's Vote").tag(PlaceMode.vote)
                }
                .pickerStyle(.segmented)
            }
            if mode != .notYet {
                ForEach(places) { place in
                    PlaceLabel(place: place)
                }
                .onDelete { places.remove(atOffsets: $0) }
                Button {
                    showingPlaceSearch = true
                } label: {
                    if mode == .set {
                        Label(places.isEmpty ? "Choose the place" : "Change the place", systemImage: places.isEmpty ? "plus" : "arrow.triangle.2.circlepath")
                    } else {
                        Label(places.isEmpty ? "Add places to vote on" : "Add another place", systemImage: "plus")
                    }
                }
                if mode == .vote {
                    Toggle("Others can suggest places", isOn: $allowSuggestions)
                }
            }
        } header: {
            Text(kind == .place ? "Places · pick at least 2" : "Where")
        } footer: {
            switch mode {
            case .notYet: Text("Skip it for now, set one place, or let people vote.")
            case .set: Text("Everyone sees where it is. No vote.")
            case .vote: Text(allowSuggestions
                             ? "Pick at least 2. Anyone invited can add more places once it's sent."
                             : "Pick at least 2. People choose only from these.")
            }
        }
        .onChange(of: places) { newValue in
            // Setting the place means one place: the latest pick replaces the last.
            if effectivePlaceMode == .set, newValue.count > 1, let last = newValue.last { places = [last] }
        }
        .onChange(of: placeMode) { newValue in
            if newValue == .set, places.count > 1 { places = [places[0]] }
        }
    }

    private func presetButton(_ label: String, start: Date, length: Int) -> some View {
        let end = Calendar.current.date(byAdding: .day, value: length - 1, to: start) ?? start
        let isOn = store.days.dayString(for: start) == store.days.dayString(for: firstDate)
            && store.days.dayString(for: end) == store.days.dayString(for: lastDate)
        return Button(label) {
            firstDate = start
            lastDate = end
        }
        .buttonStyle(ChipStyle(isOn: isOn, tint: Theme.blue))
        .lineLimit(1)
        .fixedSize()
    }

    private func upcomingSaturday(offset: Int) -> Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1 = Sunday
        let toSaturday = (7 - weekday) % 7
        let saturday = cal.date(byAdding: .day, value: toSaturday, to: today) ?? today
        let start = cal.date(byAdding: .day, value: offset, to: saturday) ?? saturday
        return max(start, today)
    }

    private func nextMonday() -> Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let toMonday = (9 - weekday) % 7
        return cal.date(byAdding: .day, value: toMonday == 0 ? 7 : toMonday, to: today) ?? today
    }

    // MARK: Send

    private func send() {
        var request: HangoutRequest
        switch kind {
        case .now:
            let when: NowWhen
            switch whenChoice {
            case .now: when = .rightNow
            case .tonight: when = .tonight
            case .tomorrow: when = .tomorrow
            case .day: when = .day(store.days.dayString(for: pickedDay), pickedPart)
            }
            request = .anyoneFree(when: when, activity: activity, note: note, organizerID: store.meID)
        case .date:
            let name = title.trimmingCharacters(in: .whitespaces)
            request = .findDate(title: name.isEmpty ? activity : name, activity: activity,
                                firstDay: store.days.dayString(for: firstDate), lastDay: store.days.dayString(for: lastDate),
                                parts: Array(parts), organizerID: store.meID)
        case .place:
            let name = title.trimmingCharacters(in: .whitespaces)
            request = .pickPlace(title: name.isEmpty ? "Where should we go?" : name, activity: activity, places: [], organizerID: store.meID)
        }
        request.places = effectivePlaceMode == .notYet ? [] : places
        request.placeMode = effectivePlaceMode
        request.allowsPlaceSuggestions = allowSuggestions
        if !sendToEveryone {
            request.inviteeIDs = store.members.map(\.id).filter { recipients.contains($0) || $0 == store.meID }
        }
        store.add(request)
        onSent(request.id)
    }
}

struct PlaceLabel: View {
    let place: PlaceOption

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.title2)
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).font(.body.weight(.semibold))
                Text([place.subtitle, place.address].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Link("Maps", destination: place.mapsURL)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
        }
    }
}

/// Apple Maps search; tap a result to add or remove it.
struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: [PlaceOption]
    @StateObject private var search = PlaceSearch()

    var body: some View {
        NavigationStack {
            List {
                if search.query.count < 2 {
                    Text("Search for a restaurant, bar, park or address.").foregroundStyle(.secondary)
                }
                if let error = search.errorText, search.results.isEmpty, search.query.count >= 2 {
                    Text(error).foregroundStyle(.secondary)
                }
                ForEach(search.results) { place in
                    let isOn = selected.contains { $0.name == place.name && $0.address == place.address }
                    Button {
                        if isOn {
                            selected.removeAll { $0.name == place.name && $0.address == place.address }
                        } else {
                            selected.append(place)
                        }
                    } label: {
                        HStack {
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isOn ? Theme.purple : .secondary)
                            PlaceLabel(place: place)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Apple Maps")
            .onChange(of: search.query) { _ in search.search() }
            .overlay { if search.isSearching && search.results.isEmpty { ProgressView() } }
            .navigationTitle("Suggest places")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() }
            }
        }
    }
}
