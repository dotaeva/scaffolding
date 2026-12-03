import SwiftUI
import Scaffolding

/// A flow with view routes only: nothing typed is generated for it.
@MainActor @Observable @Scaffoldable
final class LoginCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<LoginCoordinator>(root: .welcome)

    @Route func welcome() -> some View { WelcomeScreen() }
    @Route func credentials() -> some View { CredentialsScreen() }
}

extension LoginCoordinator {
    func showCredentials() {
        route(to: .credentials)                         // LoginCoordinator
    }

    func signIn() {
        ancestor(ofType: AppCoordinator.self)?.signIn()
    }

    func signInAndOpenAccount() {
        ancestor(ofType: AppCoordinator.self)?.openAccountSettings()
    }

    func signInAndCompose() {
        ancestor(ofType: AppCoordinator.self)?.openCompose(draft: "From a deep link")
    }
}

private struct WelcomeScreen: View {
    @Environment(LoginCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Welcome") {
            Button("Continue") { coordinator.showCredentials() }
        }
    }
}

private struct CredentialsScreen: View {
    @Environment(LoginCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Credentials") {
            Button("Sign in") { coordinator.signIn() }
            Button("Sign in, deep link to Account") { coordinator.signInAndOpenAccount() }
            Button("Sign in, deep link to Compose") { coordinator.signInAndCompose() }
        }
    }
}
