import SwiftUI
import SquadKit

/// Create or join sheets, opened from the squad switcher, Settings, or an invite link.
enum SquadSheet: Identifiable, Hashable {
    case create
    case join(String)

    var id: String {
        switch self {
        case .create: return "create"
        case let .join(code): return "join-\(code)"
        }
    }
}

/// The squad name at the top of Home. Tap it to switch, create or join.
struct SquadSwitcher: View {
    @EnvironmentObject private var store: SquadStore
    @Binding var sheet: SquadSheet?
    var onSettings: () -> Void = {}

    var body: some View {
        Menu {
            ForEach(store.squads) { squad in
                Button {
                    store.switchTo(squad.id)
                } label: {
                    let waiting = store.waitingCount(in: squad.id)
                    if squad.id == store.squad?.id {
                        Label(squad.name, systemImage: "checkmark")
                    } else {
                        Text(waiting > 0 ? "\(squad.name) · \(waiting) waiting" : squad.name)
                    }
                }
            }
            Divider()
            Button(action: onSettings) { Label("\(store.squadName) settings", systemImage: "gearshape") }
            Divider()
            Button { sheet = .create } label: { Label("Create a squad", systemImage: "plus") }
            Button { sheet = .join("") } label: { Label("Join with a code", systemImage: "ticket") }
        } label: {
            HStack(spacing: 6) {
                Text(store.squadName).font(.largeTitle.bold()).foregroundStyle(.primary).lineLimit(1)
                Image(systemName: "chevron.down.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("\(store.squadName). Switch squads")
    }
}

/// The squad's code, big and easy to read, with a share button.
struct InviteCard: View {
    let squad: Squad

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Invite code").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            HStack {
                Text(squad.displayCode)
                    .font(.system(size: 26, weight: .heavy, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .textSelection(.enabled)
                Spacer()
                Button {
                    UIPasteboard.general.string = squad.displayCode
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .accessibilityLabel("Copy code")
            }
            ShareLink(item: squad.inviteURL, message: Text(squad.inviteMessage)) {
                Label("Send an invite", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BigButtonStyle())
            Text("Friends download iSquad, tap Join with a code, and type this in. Capitals matter.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct CreateSquadView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var created: Squad?

    var body: some View {
        NavigationStack {
            Form {
                if let created {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(created.name).font(.title2.bold())
                            Text("You're in. Now invite your people.").foregroundStyle(.secondary)
                        }
                    }
                    Section { InviteCard(squad: created) }
                } else {
                    Section {
                        TextField("Squad name, e.g. Book club", text: $name)
                            .textInputAutocapitalization(.words)
                    } footer: {
                        Text("You'll get a code to send to everyone you want in it.")
                    }
                }
            }
            .navigationTitle(created == nil ? "New squad" : "Invite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if created == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") { created = store.createSquad(name: name) }
                            .bold()
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() }
                }
            }
        }
    }
}

struct JoinSquadView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    @State private var code: String
    @State private var error: String?

    init(code: String = "") {
        _code = State(initialValue: code)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CodeField(code: $code)
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    } else {
                        Text("Ask anyone in the squad for its code. Capitals matter.")
                    }
                }
            }
            .navigationTitle("Join a squad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Join", action: join)
                        .bold()
                        .disabled(InviteCode.normalize(code) == nil)
                }
            }
        }
    }

    private func join() {
        switch store.joinSquad(code: code) {
        case .success: dismiss()
        case let .failure(reason): error = JoinSquadView.message(for: reason)
        }
    }

    static func message(for error: SquadStore.JoinError) -> String {
        switch error {
        case .badCode: return "Codes are twelve letters and numbers, like Ab3d-Ef5h-Jk7m. Capitals matter."
        case .notFound: return "No squad with that code yet. Check it with whoever sent it."
        }
    }
}

/// A big monospaced field for typing a code.
struct CodeField: View {
    @Binding var code: String

    var body: some View {
        TextField("Ab3d-Ef5h-Jk7m", text: $code)
            .font(.system(size: 22, weight: .bold, design: .monospaced))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            .minimumScaleFactor(0.6)
    }
}
