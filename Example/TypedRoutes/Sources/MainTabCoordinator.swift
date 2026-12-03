import SwiftUI
import Scaffolding

/// Tabs. A typed tab names its child as the first element of the tuple.
@MainActor @Observable @Scaffoldable
final class MainTabCoordinator: @MainActor TabCoordinatable {
    var tabItems = TabItems<MainTabCoordinator>(tabs: [.home, .browse])

    @Route func home() -> (HomeCoordinator, some View) {
        (HomeCoordinator(), Label("Home", systemImage: "house"))
    }

    @Route func browse() -> (BrowseCoordinator, some View) {
        (BrowseCoordinator(), Label("Browse", systemImage: "sidebar.left"))
    }

    @Route func compose(draft: String) -> ComposeCoordinator { ComposeCoordinator(draft: draft) }
}

extension MainTabCoordinator {
    func compose() {
        present(.compose(draft: "New message"))         // ComposeCoordinator?, discarded
    }

    func composeAndPreview() {
        present(.compose(draft: "Preview me"), as: .fullScreenCover)?.route(to: .preview)
    }

    /// Switches tab and drives the child that the selection returns.
    func browse(userID: Int) {
        selectFirstTab(.browse)?.select(userID: userID) // BrowseCoordinator?
    }

    /// A re-tap pops the tab's flow to its root.
    func shouldSelect(tab: Destinations.Meta, isReselection: Bool) -> Bool {
        guard isReselection else { return true }
        switch tab {
        case .home: selectFirstTab(.home)?.popToRoot()
        case .browse: selectFirstTab(.browse)?.clear()
        case .compose: break
        }
        return true
    }
}
