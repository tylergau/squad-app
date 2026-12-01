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

/// First-launch wizard: who you are, solo or with a partner, look, and permissions.
struct WelcomeView: View {
    @EnvironmentObject private var store: SquadStore
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("onboarded") private var onboarded = false

    enum Step: Int, CaseIterable { case hello, who, partner, look, permissions }
    @State private var step: Step = .hello
    @State private var withPartner = true
    @State private var calendarStatus: String?
    @State private var notificationStatus: String?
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
                    case .who: who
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
            }
            .padding(24)
        }
    }

    private func next() {
        if step == .partner && !withPartner { store.setMyPartner(nil) }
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
            Text("Plan hangouts with \(Squad.groupName) without the endless group-chat back and forth.")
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

    private var who: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Which one are you?").font(.title.bold())
            Text("Tap your name.").foregroundStyle(.secondary)
            ForEach(store.members) { member in
                Button {
                    store.meID = member.id
                } label: {
                    HStack(spacing: 12) {
                        Avatar(member: member, size: 36)
                        Text(member.name).font(.headline).foregroundStyle(.primary)
                        Spacer()
                        if store.meID == member.id {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent).font(.title3)
                        }
                    }
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var partner: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Planning for…").font(.title.bold())
            Picker("Planning for", selection: $withPartner) {
                Text("Just me").tag(false)
                Text("Me + a partner").tag(true)
            }
            .pickerStyle(.segmented)
            if withPartner {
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
                Text("Picking someone who's already paired moves them to you. You can change this later in Group settings.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("You'll answer just for yourself. You can add a partner any time in Group settings.")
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
