import SwiftUI
import EventKit
import UserNotifications
import SquadKit

/// Settings: everything the welcome wizard asks, plus the group's members.
struct GroupSettingsView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("onboarded") private var onboarded = true
    @State private var addingMember = false
    @State private var calendarAllowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    @State private var notificationsAllowed: Bool?
    private let calendar = CalendarService()

    var body: some View {
        NavigationStack {
            List {
                Section("Profile") {
                    Picker("I am", selection: $store.meID) {
                        ForEach(store.members) { Text($0.name).tag($0.id) }
                    }
                    Picker("Planning for", selection: Binding(get: { store.partner?.id ?? "" },
                                                              set: { store.setMyPartner($0.isEmpty ? nil : $0) })) {
                        Text("Just me").tag("")
                        ForEach(store.members.filter { $0.id != store.meID }) { Text("Me + \($0.name)").tag($0.id) }
                    }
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

                Section {
                    ForEach(store.members) { member in
                        HStack(spacing: 12) {
                            Avatar(member: member, size: 32)
                            VStack(alignment: .leading) {
                                Text(member.id == store.meID ? "\(member.name) (you)" : member.name)
                                if let partnerID = member.partnerID, let partner = store.member(partnerID) {
                                    Text("Partner: \(partner.name)").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Button {
                        addingMember = true
                    } label: {
                        Label("Add someone to the group", systemImage: "person.badge.plus")
                    }
                } header: {
                    Text("\(Squad.groupName) · \(store.members.count) people")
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
                    Text("Once sign-in is set up, they'll get an invite link to join.")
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
