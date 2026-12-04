import SwiftUI
import Scaffolding

/// A flow mixing every route shape: views and children, with and without parameters.
@MainActor @Observable @Scaffoldable
final class HomeCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<HomeCoordinator>(root: .home)
    var lastPickedName = "nothing"

    // View routes.
    @Route func home() -> some View { HomeScreen() }
    @Route func detail(id: Int) -> some View { DetailScreen(id: id) }

    // Child routes name the coordinator they build.
    @Route func settings() -> SettingsCoordinator { .init() }

    @Route func profile(userID: Int) -> ProfileCoordinator { .init(userID: userID) }

    // A child route inside #if keeps the untyped call: navigation to it
    // returns Self.
    #if os(iOS)
    @Route func help() -> SettingsCoordinator { .init() }
    #endif
}

extension HomeCoordinator {
    // MARK: View routes return Self, as before

    func openDetail(id: Int) {
        route(to: .detail(id: id))                      // HomeCoordinator
    }

    // MARK: Push

    func openSettings() {
        route(to: .settings)                            // SettingsCoordinator?, discarded
    }

    func openAccount() {
        route(to: .settings)?.route(to: .account)       // .account is SettingsCoordinator's route
    }

    func openProfile(userID: Int) {
        let profile = route(to: .profile(userID: userID)) // ProfileCoordinator?
        print("Pushed profile for user", profile?.userID ?? -1)
    }

    func openProfileEditor(userID: Int) {
        route(to: .profile(userID: userID))?.edit()
    }

    func openSettingsOnce() {
        // A .distinct skip returns nil, so nothing is chained onto it.
        let settings = route(to: .settings, policy: .distinct)
        print("Pushed:", settings != nil)
    }

    // MARK: Present

    func presentSettings() {
        present(.settings)                              // sheet by default
    }

    func presentAccount() {
        present(.settings)?.route(to: .account)
    }

    func presentProfile(userID: Int) {
        present(.profile(userID: userID), as: .fullScreenCover)?.edit()
    }

    // MARK: Child and result together

    /// Bound to a tuple, awaiting: hands back the child now and a closure that
    /// awaits its result. With a plain `await` it suspends and returns the result.
    func pickAccountName() async {
        let (settings, result) = present(.settings, awaiting: String.self)
        settings?.route(to: .account)                   // configure before waiting
        lastPickedName = await result() ?? "nothing"
    }

    // MARK: Back to a child already on the stack

    func backToSettings() {
        popToFirst(.settings)?.popToRoot()              // SettingsCoordinator?
    }

    // MARK: Conditional routes stay untyped

    func openHelp() {
        route(to: .help)                                // HomeCoordinator
    }

    func browse(userID: Int) {
        ancestor(ofType: MainTabCoordinator.self)?.browse(userID: userID)
    }

    // MARK: Up the tree

    func compose() {
        ancestor(ofType: MainTabCoordinator.self)?.compose()
    }

    func composeAndPreview() {
        ancestor(ofType: MainTabCoordinator.self)?.composeAndPreview()
    }

    func signOut() {
        ancestor(ofType: AppCoordinator.self)?.signOut()
    }
}

private struct HomeScreen: View {
    @Environment(HomeCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Home") {
            Section("View route") {
                Button("Push detail 1") { coordinator.openDetail(id: 1) }
            }
            Section("Typed push") {
                Button("Push settings") { coordinator.openSettings() }
                Button("Push settings, then account") { coordinator.openAccount() }
                Button("Push profile 7") { coordinator.openProfile(userID: 7) }
                Button("Push profile 7, then edit") { coordinator.openProfileEditor(userID: 7) }
                Button("Push settings (.distinct)") { coordinator.openSettingsOnce() }
            }
            Section("Typed present") {
                Button("Sheet: settings") { coordinator.presentSettings() }
                Button("Sheet: settings, then account") { coordinator.presentAccount() }
                Button("Cover: profile 9, then edit") { coordinator.presentProfile(userID: 9) }
            }
            Section("Child and result") {
                Button("Sheet: pick a name (awaiting: tuple)") { Task { await coordinator.pickAccountName() } }
                LabeledContent("Last picked", value: coordinator.lastPickedName)
            }
            Section("Conditional route") {
                Button("Push help") { coordinator.openHelp() }
            }
            Section("Tab shell") {
                Button("Browse user 2") { coordinator.browse(userID: 2) }
                Button("Compose") { coordinator.compose() }
                Button("Compose, then preview") { coordinator.composeAndPreview() }
                Button("Sign out", role: .destructive) { coordinator.signOut() }
            }
        }
    }
}

private struct DetailScreen: View {
    let id: Int
    @Environment(HomeCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Detail \(id)") {
            Button("Push detail \(id + 1)") { coordinator.openDetail(id: id + 1) }
            Button("Push settings") { coordinator.openSettings() }
            Button("Back to the first settings") { coordinator.backToSettings() }
            Button("Pop to root") { coordinator.popToRoot() }
        }
    }
}
