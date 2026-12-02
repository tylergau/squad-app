import SwiftUI
import EventKit
import UserNotifications
import SquadKit

/// Settings: everything the welcome wizard asks, plus your squads and their members.
struct GroupSettingsView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("onboarded") private var onboarded = true
    @State private var addingMember = false
    @State private var calendarAllowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    @State private var notificationsAllowed: Bool?
    @State private var name = ""
    @State private var squadSheet: SquadSheet?
    @State private var confirmingLeave = false
    private let calendar = CalendarService()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("Name")
                        TextField("Your name", text: $name)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.words)
                            .onSubmit { store.setMyName(name) }
                    }
                    Picker("Planning for", selection: Binding(get: { store.partner?.id ?? "" },
                                                              set: { store.setMyPartner($0.isEmpty ? nil : $0) })) {
                        Text("Just me").tag("")
                        ForEach(store.members.filter { $0.id != store.meID }) { Text("Me + \($0.name)").tag($0.id) }
                    }
                } header: {
                    Text("Profile")
                } footer: {
                    Text("Your partner can fill in your times, and you theirs, in every squad you're both in.")
                }

                Section("Your squads") {
                    ForEach(store.squads) { squad in
                        Button {
                            store.switchTo(squad.id)
                        } label: {
                            HStack {
                                Text(squad.name).foregroundStyle(.primary)
                                Spacer()
                                if squad.id == store.squad?.id {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                } else {
                                    Text("\(squad.members.count)").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Button { squadSheet = .create } label: { Label("Create a squad", systemImage: "plus") }
                    Button { squadSheet = .join("") } label: { Label("Join with a code", systemImage: "ticket") }
                }

                if let squad = store.squad {
                    Section { InviteCard(squad: squad) } header: { Text("Invite to \(squad.name)") }
                }

                Section {
                    HStack {
                        Label("Calendar", systemImage: "calendar")
                        Spacer()
                        if calendarAllowed {
                            Text("Allowed").foregroundStyle(.secondary)
                        } else {
                            Button("Allow") {
                                Task { calendarAllowed = (try? await calendar.requestAccess()) ?? false }
                            }
                        }
                    }
                    HStack {
                        Label("Notifications", systemImage: "bell.badge")
                        Spacer()
                        if notificationsAllowed == true {
                            Text("Allowed").foregroundStyle(.secondary)
                        } else {
                            Button("Allow") {
                                Task {
                                    notificationsAllowed = (try? await UNUserNotificationCenter.current()
                                        .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                                }
                            }
                        }
                    }
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open iPhone Settings", destination: url)
                    }
                } header: {
                    Text("Permissions")
                } footer: {
                    Text("Calendar only pre-fills your own answers and never leaves your phone. Notifications are only for new requests and one nudge if you haven't answered. If you said no before, change it in iPhone Settings.")
                }

                if let squad = store.squad {
                Section {
                    ForEach(store.members) { member in
                        HStack(spacing: 12) {
                            Avatar(member: member, size: 32)
                            VStack(alignment: .leading) {
                                Text(member.id == store.meID ? "\(member.name) (you)" : member.name)
                                let detail = [
                                    member.partnerID.flatMap { store.member($0) }.map { "Partner: \($0.name)" },
                                    member.isPlaceholder ? "Hasn't joined yet" : nil,
                                ].compactMap { $0 }.joined(separator: " · ")
                                if !detail.isEmpty {
                                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Button {
                        addingMember = true
                    } label: {
                        Label("Add someone by name", systemImage: "person.badge.plus")
                    }
                    Button(role: .destructive) {
                        confirmingLeave = true
                    } label: {
                        Text("Leave \(squad.name)")
                    }
                } header: {
                    Text("\(squad.name) · \(store.members.count) people")
                } footer: {
                    Text("People you add by name can be planned around right away. When they join with the code using the same name, they take that spot.")
                }
                .confirmationDialog("Leave \(squad.name)?", isPresented: $confirmingLeave, titleVisibility: .visible) {
                    Button("Leave", role: .destructive) { store.leaveSquad(squad.id) }
                } message: {
                    Text("You can rejoin later with the code.")
                }
                }

                if let squad = store.squad {
                    Section {
                        NavigationLink {
                            ActivitiesEditor()
                        } label: {
                            HStack {
                                Text("Activities")
                                Spacer()
                                Text(squad.activities.prefix(3).joined(separator: ", ") + (squad.activities.count > 3 ? "…" : ""))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    } header: {
                        Text("What \(squad.name) does")
                    } footer: {
                        Text("These are the choices under What when someone in \(squad.name) asks to hang out.")
                    }
                }

                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Button("Run the welcome again") {
                        onboarded = false
                        dismiss()
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .sheet(isPresented: $addingMember) { AddMemberView() }
            .sheet(item: $squadSheet) { sheet in
                switch sheet {
                case .create: CreateSquadView()
                case let .join(code): JoinSquadView(code: code)
                }
            }
            .onAppear { name = store.myName }
            .onDisappear { store.setMyName(name) }
            .task {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                notificationsAllowed = settings.authorizationStatus == .authorized
            }
        }
    }
}

struct AddMemberView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var partnerID = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                } footer: {
                    Text("Send them the squad's code too. When they join with this name, they take this spot.")
                }
                Section("Partner of") {
                    Picker("Partner of", selection: $partnerID) {
                        Text("Nobody").tag("")
                        ForEach(store.members) { Text($0.name).tag($0.id) }
                    }
                }
            }
            .navigationTitle("Add someone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.addMember(name: name, partnerOf: partnerID.isEmpty ? nil : partnerID)
                        dismiss()
                    }
                    .bold()
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Edit the current squad's "What" choices: remove, reorder, add your own.
struct ActivitiesEditor: View {
    @EnvironmentObject private var store: SquadStore
    @State private var items: [String] = []
    @State private var newItem = ""
    @State private var loaded = false

    var body: some View {
        List {
            Section {
                ForEach(items, id: \.self) { Text($0) }
                    .onDelete { items.remove(atOffsets: $0); save() }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1); save() }
                HStack {
                    TextField("Add one, e.g. Pickleball", text: $newItem)
                        .textInputAutocapitalization(.sentences)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text("Swipe left to remove one, or tap Edit to reorder. \"Anything\" is always offered too.")
            }
            Section {
                Button("Reset to the defaults") {
                    items = Squad.presetActivities
                    save()
                }
            }
        }
        .navigationTitle("Activities")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            items = store.squad?.activities ?? Squad.presetActivities
        }
    }

    private func add() {
        let trimmed = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !items.contains(where: { $0.lowercased() == trimmed.lowercased() }) else { newItem = ""; return }
        items.append(trimmed)
        newItem = ""
        save()
    }

    private func save() {
        store.setActivities(items)
    }
}
