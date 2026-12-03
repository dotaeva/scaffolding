import SwiftUI
import Scaffolding

@MainActor @Observable @Scaffoldable
final class SettingsCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<SettingsCoordinator>(root: .general)

    @Route func general() -> some View { GeneralScreen() }
    @Route func account() -> some View { AccountScreen() }
}

extension SettingsCoordinator {
    func openAccount() {
        route(to: .account)
    }

    func close() {
        dismissCoordinator()
    }

    /// Finishes the flow with a value for whoever is awaiting one.
    func finish(name: String) {
        dismissCoordinator(returning: name)
    }
}

private struct GeneralScreen: View {
    @Environment(SettingsCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Settings") {
            Button("Account") { coordinator.openAccount() }
            Button("Close settings") { coordinator.close() }
        }
    }
}

private struct AccountScreen: View {
    @Environment(SettingsCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Account") {
            Button("Return \"Ada\"") { coordinator.finish(name: "Ada") }
            Button("Close settings") { coordinator.close() }
        }
    }
}
