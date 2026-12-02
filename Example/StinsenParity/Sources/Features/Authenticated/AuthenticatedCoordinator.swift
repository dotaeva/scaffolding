import SwiftUI
import Scaffolding

/// The signed-in shell: four independent tabs, each its own flow.
///
/// The Stinsen demo wraps three of these tabs in `NavigationViewCoordinator`
/// to give them a navigation container. Here each tab route just returns
/// its `FlowCoordinatable`, which supplies its own `NavigationStack`.
@MainActor
@Observable
@Scaffoldable
final class AuthenticatedCoordinator: @MainActor TabCoordinatable {
    var tabItems = TabItems<AuthenticatedCoordinator>(
        tabs: [.home, .todos, .profile, .testbed]
    )

    let user: User
    let store: TodosStore
    let toasts: ToastCenter

    init(user: User, toasts: ToastCenter) {
        self.user = user
        self.store = TodosStore(user: user)
        self.toasts = toasts
    }

    // MARK: Routes
    // (Child, some View) ⇒ a coordinator tab plus its label. Naming the
    // concrete child makes `selectFirstTab(.todos)` return it.

    @Route func home() -> (HomeCoordinator, some View) { makeHome() }

    @Route func todos() -> (TodosCoordinator, some View) { makeTodos() }

    @Route func profile() -> (ProfileCoordinator, some View) { makeProfile() }

    @Route func testbed() -> (TestbedCoordinator, some View) { makeTestbed() }

    /// Intercepts **UI-driven** tab changes.
    ///
    /// Re-tapping the selected tab pops that flow to its root, which is
    /// what the Stinsen demo wires up with `onTapped`.
    func shouldSelect(tab: Destinations.Meta, isReselection: Bool) -> Bool {
        guard isReselection else { return true }
        popTabToRoot(tab)
        return true
    }
}
