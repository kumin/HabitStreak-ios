import SwiftUI
import HabitKit

@main
struct HabitStreakApp: App {
    /// One store for the whole app; it talks to the backend on http://localhost:8080.
    @State private var store = HabitStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
        }
    }
}
