import SwiftUI
import Scaffolding

/// A child that needs a parameter. Reached from Home (push, cover) and Browse (detail column).
@MainActor @Observable @Scaffoldable
final class ProfileCoordinator: @MainActor FlowCoordinatable {
    let userID: Int
    var stack = FlowStack<ProfileCoordinator>(root: .overview)

    init(userID: Int) {
        self.userID = userID
    }

    @Route func overview() -> some View { ProfileScreen(userID: userID) }
    @Route func editor() -> some View { ProfileEditorScreen(userID: userID) }
}

extension ProfileCoordinator {
    func edit() {
        route(to: .editor)
    }

    func close() {
        dismissCoordinator()
    }
}

private struct ProfileScreen: View {
    let userID: Int
    @Environment(ProfileCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Profile \(userID)") {
            Button("Edit") { coordinator.edit() }
            // A detail column is structural and cannot dismiss itself.
            if coordinator.routeType != .root {
                Button("Close profile") { coordinator.close() }
            }
        }
    }
}

private struct ProfileEditorScreen: View {
    let userID: Int
    @Environment(ProfileCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Edit profile \(userID)") {
            Button("Back") { coordinator.pop() }
        }
    }
}
