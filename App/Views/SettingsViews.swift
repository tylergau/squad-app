import SwiftUI
import EventKit
import UserNotifications
import SquadKit

/// Personal settings (top right): you, your partner, your squads, permissions, look.
struct PersonalSettingsView: View {
    @EnvironmentObject private var store: SquadStore
    @EnvironmentObject private var pro: ProStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("onboarded") private var onboarded = true
    @State private var calendarAllowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    @State private var notificationsAllowed: Bool?
    @State private var name = ""
    @State private var squadSheet: SquadSheet?
    @State private var leaving: Squad?
    @State private var showingPro = false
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
                    Picker("Planning for", selection: Binding(get: { store.partnerAnywhere?.id ?? "" },
                                                              set: { store.setMyPartner($0.isEmpty ? nil : $0) })) {
                        Text("Just me").tag("")
                        ForEach(store.people) { Text("Me + \($0.name)").tag($0.id) }
                    }
                } header: {
                    Text("Profile")
                } footer: {
                    Text("Your partner can fill in your times, and you theirs, in every squad you're both in.")
                }

                Section {
                    ForEach(store.squads) { squad in
                        Button {
                            store.switchTo(squad.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(squad.name).foregroundStyle(.primary)
                                    Text("\(squad.members.count) people").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if squad.id == store.squad?.id {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                        }
                        .swipeActions {
                            Button("Leave", role: .destructive) { leaving = squad }
                        }
                    }
                    Button { squadSheet = .create } label: { Label("Create a squad", systemImage: "plus") }
                    Button { squadSheet = .join("") } label: { Label("Join with a code", systemImage: "ticket") }
                } header: {
                    Text("My squads")
                } footer: {
                    Text(store.squads.isEmpty ? "You're not in any squads yet." : "Tap one to switch to it. Swipe left to leave.")
                }

                Section {
                    if pro.isPro {
                        Label("iSquad Pro is unlocked", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.accent)
                    } else {
                        Button {
                            showingPro = true
                        } label: {
                            HStack {
                                Label("Get iSquad Pro", systemImage: "person.3.fill")
                                Spacer()
                                if let price = pro.price {
                                    Text(price).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Button("Restore Purchases") { Task { await pro.restore() } }
                        .disabled(pro.isWorking)
                    if let notice = pro.notice {
                        Text(notice).font(.footnote).foregroundStyle(.secondary)
                    }
                    #if DEBUG
                    // Testing builds only (what the isquad installer and Xcode make): switch between free and Pro.
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pro.isPro ? "Testing build · Pro is on" : "Testing build · free user")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 16) {
                            if !pro.isPro {
                                Button("Unlock Pro") { pro.setTestUnlock(true) }
                            }
                            Button("Reset Pro", role: .destructive) { pro.resetForTesting() }
                        }
                        .font(.footnote)
                        .buttonStyle(.borderless)
                    }
                    #endif
                } header: {
                    HStack(spacing: 6) { Text("iSquad Pro"); if !pro.isPro { ProBadge() } }
                } footer: {
                    Text(pro.isPro
                         ? "Thanks! You can be in as many squads as you like."
                         : "Free includes one squad with everything in it. Pro lets you be in as many as you like. Pay once, no subscription.")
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
            .navigationTitle("My settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .sheet(item: $squadSheet) { sheet in
                switch sheet {
                case .create: CreateSquadView()
                case let .join(code): JoinSquadView(code: code)
                }
            }
            .sheet(isPresented: $showingPro) { ProPaywallView() }
            .confirmationDialog("Leave \(leaving?.name ?? "")?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
                                titleVisibility: .visible, presenting: leaving) { squad in
                Button("Leave", role: .destructive) { store.leaveSquad(squad.id) }
            } message: { _ in
                Text("You can rejoin later with the code.")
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

/// Squad settings (bottom of Home): name, invite code, members, activities.
struct SquadSettingsView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @State private var addingMember = false
    @State private var confirmingLeave = false
    @State private var squadName = ""

    var body: some View {
        NavigationStack {
            List {
                if let squad = store.squad {
                    Section("Name") {
                        TextField("Squad name", text: $squadName)
                            .textInputAutocapitalization(.words)
                            .onSubmit { store.renameSquad(squadName) }
                    }

                    Section { InviteCard(squad: squad) } header: { Text("Invite people") }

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
                    } header: {
                        Text("Members · \(store.members.count)")
                    } footer: {
                        Text("People you add by name can be planned around right away. When they join with the code using the same name, they take that spot.")
                    }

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
                        Text("What we do")
                    } footer: {
                        Text("The choices under What when someone in \(squad.name) asks to hang out.")
                    }

                    Section {
                        Button("Leave \(squad.name)", role: .destructive) { confirmingLeave = true }
                    }
                    .confirmationDialog("Leave \(squad.name)?", isPresented: $confirmingLeave, titleVisibility: .visible) {
                        Button("Leave", role: .destructive) {
                            store.leaveSquad(squad.id)
                            dismiss()
                        }
                    } message: {
                        Text("You can rejoin later with the code.")
                    }
                } else {
                    Text("You're not in a squad yet.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle(store.squad.map { "\($0.name) settings" } ?? "Squad settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .sheet(isPresented: $addingMember) { AddMemberView() }
            .onAppear { squadName = store.squadName }
            .onDisappear { store.renameSquad(squadName) }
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
