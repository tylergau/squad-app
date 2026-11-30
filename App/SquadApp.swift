import SwiftUI
import SquadKit

@main
struct SquadApp: App {
    @StateObject private var store = AvailabilityStore.sample()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}

struct ContentView: View {
    /// Launching with `-startTab group` (or `me`) opens that tab; CI uses it for screenshots.
    @State private var tab = UserDefaults.standard.string(forKey: "startTab") ?? "home"

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house") }
                .tag("home")
            GroupGridView()
                .tabItem { Label("Group", systemImage: "person.3") }
                .tag("group")
            MyAvailabilityView()
                .tabItem { Label("Me", systemImage: "calendar") }
                .tag("me")
        }
    }
}
