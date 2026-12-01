import SwiftUI
import SquadKit

/// Members, partners, adding people, and appearance.
struct GroupSettingsView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("onboarded") private var onboarded = true
    @State private var addingMember = false

    var body: some View {
        NavigationStack {
            List {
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

                Section("My partner") {
                    Picker("Partner", selection: Binding(get: { store.partner?.id ?? "" },
                                                         set: { store.setMyPartner($0.isEmpty ? nil : $0) })) {
                        Text("None").tag("")
                        ForEach(store.members.filter { $0.id != store.meID }) { Text($0.name).tag($0.id) }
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
            .navigationTitle("Group settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .sheet(isPresented: $addingMember) { AddMemberView() }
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
