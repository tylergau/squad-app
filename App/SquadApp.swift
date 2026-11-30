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
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "house") }
            GroupGridView()
                .tabItem { Label("Group", systemImage: "person.3") }
            MyAvailabilityView()
                .tabItem { Label("Me", systemImage: "calendar") }
        }
    }
}
