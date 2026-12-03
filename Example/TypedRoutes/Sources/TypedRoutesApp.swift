import SwiftUI
import Scaffolding

@main
struct TypedRoutesApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            coordinator.view
        }
    }
}
