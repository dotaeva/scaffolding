import SwiftUI
import Scaffolding

/// Root: swaps between the signed-out flow and the tab shell.
@MainActor @Observable @Scaffoldable
final class AppCoordinator: @MainActor RootCoordinatable {
    var root = Root<AppCoordinator>(root: .login)

    @Route func login() -> LoginCoordinator { .init() }

    @Route func main() -> MainTabCoordinator { .init() }
}

extension AppCoordinator {
    func signIn() {
        setRoot(.main)
    }

    func signOut() {
        dismissAllModals()
        setRoot(.login)
    }

    /// Deep link: root -> tab -> flow -> child flow -> screen.
    func openAccountSettings() {
        setRoot(.main)?                                 // MainTabCoordinator?
            .selectFirstTab(.home)?                     // HomeCoordinator?
            .route(to: .settings)?                      // SettingsCoordinator?
            .route(to: .account)
    }

    /// Deep link that ends in a modal owned by the tab shell.
    func openCompose(draft: String) {
        setRoot(.main)?.present(.compose(draft: draft))?.route(to: .preview)
    }
}
