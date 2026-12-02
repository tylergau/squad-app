import SwiftUI
import SquadKit

struct HomeView: View {
    @EnvironmentObject private var store: SquadStore
    @State private var path = NavigationPath()
    @State private var composer: Composer?
    @State private var openedStartScreen = false
    @State private var showingSettings = false
    @State private var showingSquadSettings = false
    @State private var squadSheet: SquadSheet?
    @State private var showingInvite = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if store.squad == nil {
                    NoSquadView(sheet: $squadSheet)
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                AvatarStack(members: Array(store.members.prefix(8)), size: 30)
                                Spacer()
                                LogoMark(size: 34)
                            }
                            SquadSwitcher(sheet: $squadSheet) { showingSquadSettings = true }
                            HStack {
                                Text(store.members.count == 1 ? "Just you so far" : "\(store.members.count) people")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    showingInvite = true
                                } label: {
                                    Label("Invite", systemImage: "person.badge.plus")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 4, trailing: 4))

                        VStack(spacing: 10) {
                            ActionButton(type: .now, detail: "Ask the group for right now or tonight") { composer = .now }
                            ActionButton(type: .date, detail: "Set a range, everyone taps their times") { composer = .date }
                            ActionButton(type: .place, detail: "Vote on where to go") { composer = .place }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                    }

                    if !store.needsMyAnswer.isEmpty {
                        Section("Needs your answer") {
                            ForEach(store.needsMyAnswer) { RequestRow(request: $0, needsMe: true) }
                        }
                    }
                    if !store.upcomingPlans.isEmpty {
                        Section("Coming up") {
                            ForEach(store.upcomingPlans) { PlanRow(plan: $0) }
                        }
                    }
                    if !store.waitingOnOthers.isEmpty {
                        Section("Waiting on others") {
                            ForEach(store.waitingOnOthers) { RequestRow(request: $0, needsMe: false) }
                        }
                    }
                    Section {
                        Button {
                            showingSquadSettings = true
                        } label: {
                            HStack {
                                Label("\(store.squadName) settings", systemImage: "gearshape.fill")
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                        }
                    } footer: {
                        Text("Members, invite code and activities")
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: { Image(systemName: "person.crop.circle") }
                        .accessibilityLabel("My settings")
                }
            }
            .sheet(isPresented: $showingSettings) { PersonalSettingsView() }
            .sheet(isPresented: $showingSquadSettings) { SquadSettingsView() }
            .sheet(item: $squadSheet) { sheet in
                switch sheet {
                case .create: CreateSquadView()
                case let .join(code): JoinSquadView(code: code)
                }
            }
            .sheet(isPresented: $showingInvite) {
                if let squad = store.squad {
                    NavigationStack {
                        Form {
                            Section { InviteCard(squad: squad) } header: { Text(squad.name) }
                        }
                        .navigationTitle("Invite")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingInvite = false }.bold() } }
                    }
                    .presentationDetents([.medium, .large])
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .request(id): RequestDetailView(requestID: id)
                }
            }
            .sheet(item: $composer) { kind in
                NewRequestView(kind: kind) { newID in
                    composer = nil
                    path.append(Route.request(newID))
                }
            }
            .onAppear(perform: openStartScreen)
            .onOpenURL { url in
                // isquad://join/CODE from an invite.
                if let code = InviteCode.code(from: url) {
                    squadSheet = .join(InviteCode.display(code))
                    return
                }
                // isquad://new/date and isquad://new/place, from the iMessage extension.
                guard url.scheme == "isquad", url.host == "new", store.squad != nil else { return }
                switch url.lastPathComponent {
                case "date": composer = .date
                case "place": composer = .place
                default: composer = .now
                }
            }
        }
    }

    /// Screenshot hooks: -startScreen date | place | now | pick
    private func openStartScreen() {
        guard !openedStartScreen else { return }
        openedStartScreen = true
        switch UserDefaults.standard.string(forKey: "startScreen") {
        case "date", "pick": path.append(Route.request("holiday-dinner"))
        case "place": path.append(Route.request("sunday-brunch"))
        case "now": composer = .now
        case "newdate": composer = .date
        case "settings": showingSettings = true
        case "squad": showingSquadSettings = true
        case "invite": showingInvite = true
        case "join": squadSheet = .join("TheS-quad-7777")
        case "create": squadSheet = .create
        default: break
        }
    }
}

/// Home when you're not in any squad yet.
struct NoSquadView: View {
    @Binding var sheet: SquadSheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LogoMark(size: 56)
            Text("Start a squad").font(.largeTitle.bold())
            Text("A squad is a group you plan with: your friends, your family, a team. You can be in as many as you like.")
                .foregroundStyle(.secondary)
            Button("Create a squad") { sheet = .create }
                .buttonStyle(BigButtonStyle())
            Button("Join with a code") { sheet = .join("") }
                .buttonStyle(BigButtonStyle(tint: Theme.blue))
        }
        .padding(.vertical, 12)
    }
}

struct ActionButton: View {
    let type: RequestType
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: Theme.icon(for: type))
                    .font(.title2.weight(.semibold))
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.title).font(.headline)
                    Text(detail).font(.subheadline).opacity(0.9)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(Theme.color(for: type), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct RequestRow: View {
    @EnvironmentObject private var store: SquadStore
    let request: HangoutRequest
    let needsMe: Bool

    var body: some View {
        NavigationLink(value: Route.request(request.id)) {
            HStack(spacing: 12) {
                TypeIcon(type: request.type)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.title(of: request)).font(.body.weight(.semibold))
                    Text(store.subtitle(of: request)).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if needsMe {
                    Text("Your turn")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .foregroundStyle(.white)
                        .background(Theme.accent, in: Capsule())
                }
            }
        }
    }
}

struct PlanRow: View {
    @EnvironmentObject private var store: SquadStore
    let plan: ConfirmedPlan

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(plan.start.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.caption2.weight(.bold))
                Text(plan.start.formatted(.dateTime.day())).font(.title3.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.title).font(.body.weight(.semibold))
                Text([plan.slot.part == .anyTime ? "Any time" : plan.start.formatted(date: .omitted, time: .shortened), plan.place?.name].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct PlansView: View {
    @EnvironmentObject private var store: SquadStore

    var body: some View {
        NavigationStack {
            List {
                Section("Open requests") {
                    if store.openRequests.isEmpty {
                        Text("Nothing open").foregroundStyle(.secondary)
                    }
                    ForEach(store.openRequests) { RequestRow(request: $0, needsMe: $0.needsAnswer(from: store.meID)) }
                }
                Section("Calendar") {
                    if store.squadPlans.isEmpty {
                        Text("Nothing locked in yet").foregroundStyle(.secondary)
                    }
                    ForEach(store.squadPlans) { PlanRow(plan: $0) }
                }
            }
            .navigationTitle(store.squad == nil ? "Plans" : "Plans · \(store.squadName)")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .request(id): RequestDetailView(requestID: id)
                }
            }
        }
    }
}
