import SwiftUI
import Scaffolding

/// Split view: the detail column is a typed child with a parameter.
@MainActor @Observable @Scaffoldable
final class BrowseCoordinator: @MainActor SplitCoordinatable {
    var columns = SplitColumns<BrowseCoordinator>(sidebar: .people, detail: .placeholder)

    /// Domain state: what the sidebar highlights. Guards re-selection.
    var selectedUserID: Int?

    @Route func people() -> some View { PeopleScreen() }
    @Route func placeholder() -> some View { PlaceholderScreen() }

    @Route func profile(userID: Int) -> ProfileCoordinator { ProfileCoordinator(userID: userID) }
}

extension BrowseCoordinator {
    func select(userID: Int) {
        guard selectedUserID != userID else { return }
        selectedUserID = userID
        setDetail(.profile(userID: userID))             // ProfileCoordinator?, discarded
    }

    func selectAndEdit(userID: Int) {
        selectedUserID = userID
        setDetail(.profile(userID: userID))?.edit()
    }

    func clear() {
        selectedUserID = nil
        setDetail(.placeholder)                         // BrowseCoordinator
    }
}

private struct PeopleScreen: View {
    @Environment(BrowseCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "People") {
            ForEach(1...3, id: \.self) { userID in
                Button("User \(userID)") { coordinator.select(userID: userID) }
                    .listRowBackground(coordinator.selectedUserID == userID ? Color.accentColor.opacity(0.15) : nil)
            }
            Button("User 4, straight to the editor") { coordinator.selectAndEdit(userID: 4) }
            Button("Clear selection") { coordinator.clear() }
        }
    }
}

private struct PlaceholderScreen: View {
    var body: some View {
        ContentUnavailableView("No profile selected", systemImage: "person.crop.circle")
    }
}
