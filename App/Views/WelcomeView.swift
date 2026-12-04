import SwiftUI
import UserNotifications
import SquadKit

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "Match iPhone"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// First-launch wizard: your name, create or join a squad, solo or with a partner, look, and permissions.
struct WelcomeView: View {
    @EnvironmentObject private var store: SquadStore
    @EnvironmentObject private var pro: ProStore
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("onboarded") private var onboarded = false

    enum Step: Int, CaseIterable { case hello, name, squad, partner, look, permissions }
    @State private var step: Step = {
        // Screenshot hook: -welcomeStep squad
        let wanted = UserDefaults.standard.string(forKey: "welcomeStep")
        return Step.allCases.first { "\($0)" == wanted } ?? .hello
    }()
    @State private var withPartner = true
    @State private var name = ""
    enum SquadChoice { case create, join, keep }
    @State private var squadChoice: SquadChoice = .create
    @State private var squadName = ""
    @State private var code = ""
    @State private var joinError: String?
    @State private var calendarStatus: String?
    @State private var notificationStatus: String?
    @State private var showingPro = false
    private let calendar = CalendarService()

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count))
                .tint(Theme.accent)
                .padding()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch step {
                    case .hello: hello
                    case .name: nameStep
                    case .squad: squadStep
                    case .partner: partner
                    case .look: look
                    case .permissions: permissions
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
            }
            HStack {
                if step != .hello {
                    Button("Back") { step = Step(rawValue: step.rawValue - 1) ?? .hello }
                        .padding(.trailing, 8)
                }
                Button(step == .permissions ? "Let's go" : "Continue", action: next)
                    .buttonStyle(BigButtonStyle())
                    .disabled(!canContinue)
                    .opacity(canContinue ? 1 : 0.5)
            }
            .padding(24)
        }
        .sheet(isPresented: $showingPro) { ProPaywallView { next() } }
    }

    private var canContinue: Bool {
        switch step {
        case .name: return !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .squad:
            switch squadChoice {
            case .create: return !squadName.trimmingCharacters(in: .whitespaces).isEmpty
            case .join: return InviteCode.normalize(code) != nil
            case .keep: return true
            }
        default: return true
        }
    }

    private func next() {
        joinError = nil
        switch step {
        case .name:
            store.setMyName(name)
        case .squad:
            // Running the welcome again while already in a squad: another one needs Pro.
            let adding = squadChoice == .create || (squadChoice == .join && !store.isMember(code: code))
            if adding && !Pro.canAddSquad(currentCount: store.squads.count, isPro: pro.isPro) {
                showingPro = true
                return
            }
            switch squadChoice {
            case .create:
                store.createSquad(name: squadName)
            case .join:
                if case let .failure(reason) = store.joinSquad(code: code) {
                    joinError = JoinSquadView.message(for: reason)
                    return
                }
            case .keep:
                break
            }
            // Coming back to this step shouldn't create or join twice.
            squadChoice = .keep
        case .partner:
            if !withPartner { store.setMyPartner(nil) }
        default:
            break
        }
        if let n = Step(rawValue: step.rawValue + 1) {
            step = n
        } else {
            onboarded = true
        }
    }

    // MARK: Steps

    private var hello: some View {
        VStack(alignment: .leading, spacing: 16) {
            LogoMark(size: 88)
            Text("Welcome to iSquad").font(.largeTitle.bold())
            Text("Plan hangouts with your people without the endless group-chat back and forth.")
                .font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 14) {
                feature(.now, "Anyone free?", "Ask about right now, tonight or any day. Everyone taps In, Maybe or Out.")
                feature(.date, "Find a date", "Pick a range. Everyone taps the mornings, afternoons and nights they're free.")
                feature(.place, "Pick a place", "Vote on spots from Apple Maps.")
            }
            .padding(.top, 8)
        }
    }

    private func feature(_ type: RequestType, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            TypeIcon(type: type, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        }
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What's your name?").font(.title.bold())
            Text("This is how you'll show up to your squads.").foregroundStyle(.secondary)
            TextField("First name", text: $name)
                .font(.title2)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(14)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .onAppear { if name.isEmpty { name = store.myName } }
    }

    private var squadStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your squad").font(.title.bold())
            Text("Start one and invite people with a code, or join one with a code someone sent you. Your first squad is free; iSquad Pro lets you be in more.")
                .foregroundStyle(.secondary)
            Picker("Squad", selection: $squadChoice) {
                Text("Create").tag(SquadChoice.create)
                Text("Join with a code").tag(SquadChoice.join)
                if !store.squads.isEmpty { Text("Keep mine").tag(SquadChoice.keep) }
            }
            .pickerStyle(.segmented)
            switch squadChoice {
            case .create:
                TextField("Squad name, e.g. The Squad", text: $squadName)
                    .font(.title3)
                    .textInputAutocapitalization(.words)
                    .padding(14)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                Text("You'll get a code to send to everyone you want in it.").font(.footnote).foregroundStyle(.secondary)
            case .join:
                CodeField(code: $code)
                    .padding(14)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                Text(joinError ?? "Twelve letters and numbers. Capitals matter.")
                    .font(.footnote)
                    .foregroundStyle(joinError == nil ? Color.secondary : Color.red)
            case .keep:
                ForEach(store.squads) { squad in
                    HStack {
                        Text(squad.name).font(.headline)
                        Spacer()
                        Text("\(squad.members.count) people").foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .onAppear { if !store.squads.isEmpty && squadName.isEmpty && code.isEmpty { squadChoice = .keep } }
    }

    private var partner: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Planning for…").font(.title.bold())
            Picker("Planning for", selection: $withPartner) {
                Text("Just me").tag(false)
                Text("Me + a partner").tag(true)
            }
            .pickerStyle(.segmented)
            if withPartner && store.members.count < 2 {
                Text("Nobody else is in \(store.squadName) yet. Once your partner joins, pick them in Settings and you can fill in each other's times.")
                    .foregroundStyle(.secondary)
            } else if withPartner {
                Text("Partners can fill in each other's times. Who's yours?").foregroundStyle(.secondary)
                ForEach(store.members.filter { $0.id != store.meID }) { member in
                    Button {
                        store.setMyPartner(member.id)
                    } label: {
                        HStack(spacing: 12) {
                            Avatar(member: member, size: 32)
                            Text(member.name).foregroundStyle(.primary)
                            Spacer()
                            if store.partner?.id == member.id {
                                Image(systemName: "heart.fill").foregroundStyle(.pink)
                            }
                        }
                        .padding(10)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
                Text("This carries over to every squad you're both in. You can change it later in Settings.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("You'll answer just for yourself. You can add a partner any time in Settings.")
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { withPartner = store.partner != nil }
    }

    private var look: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Light or dark?").font(.title.bold())
            ForEach(Appearance.allCases) { option in
                Button {
                    appearance = option.rawValue
                } label: {
                    HStack {
                        Image(systemName: option == .dark ? "moon.fill" : (option == .light ? "sun.max.fill" : "iphone"))
                            .frame(width: 28)
                        Text(option.label).foregroundStyle(.primary)
                        Spacer()
                        if appearance == option.rawValue {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Allow access").font(.title.bold())
            Text("Both are optional, and you can change them later in Settings.").foregroundStyle(.secondary)
            permissionCard(icon: "calendar", title: "Calendar",
                           detail: "Pre-fills your free times when you answer \"Find a date\". Your events stay on your phone; only the times you send are shared.",
                           status: calendarStatus) {
                Task {
                    let granted = (try? await calendar.requestAccess()) ?? false
                    calendarStatus = granted ? "Allowed" : "Not allowed"
                }
            }
            permissionCard(icon: "bell.badge", title: "Notifications",
                           detail: "Only when someone asks the group to hang out, and one nudge if you haven't answered.",
                           status: notificationStatus) {
                Task {
                    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                    notificationStatus = granted ? "Allowed" : "Not allowed"
                }
            }
        }
        .onAppear {
            if calendar.hasFullAccess { calendarStatus = "Allowed" }
        }
    }

    private func permissionCard(icon: String, title: String, detail: String, status: String?, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).font(.title2).foregroundStyle(Theme.accent).frame(width: 32)
                Text(title).font(.headline)
                Spacer()
                if let status {
                    Text(status).foregroundStyle(status == "Allowed" ? Color.green : Color.secondary).font(.subheadline.weight(.semibold))
                } else {
                    Button("Allow", action: action).buttonStyle(.borderedProminent).tint(Theme.accent)
                }
            }
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}
