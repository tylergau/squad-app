import SwiftUI
import SquadKit

@main
struct SquadApp: App {
    @StateObject private var store = SquadStore.sample()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.accent)
        }
    }
}

/// Screens that can be pushed from anywhere.
enum Route: Hashable {
    case request(String)
}

/// What the "new request" sheet is creating.
enum Composer: String, Identifiable {
    case now, date, place
    var id: String { rawValue }
}

struct RootView: View {
    /// Launching with `-startScreen <name>` opens a screen directly; CI uses it for screenshots.
    @State private var tab = UserDefaults.standard.string(forKey: "startScreen") == "plans" ? "plans" : "home"
    @AppStorage("onboarded") private var onboarded = false
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue

    var body: some View {
        tabs
            .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
            .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
                WelcomeView()
                    .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
            }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Squad", systemImage: "person.2.fill") }
                .tag("home")
            PlansView()
                .tabItem { Label("Plans", systemImage: "list.bullet.rectangle") }
                .tag("plans")
        }
    }
}
