import Foundation
import Scaffolding
import AtlasDomain
import AtlasShell
import AtlasExplore
import AtlasPlaces
import AtlasSaved

extension AtlasCoordinator {
    public func openExampleLink() {
        open(.place("lofoten", highlights: true))
    }

    @discardableResult
    public func handle(_ url: URL) -> Bool {
        guard let link = AtlasLink(url: url) else {
            session.show("This link does not point to a place in the collection.")
            return false
        }
        open(link)
        return true
    }

    public func openJourney(_ id: UUID) {
        guard store.plan(id) != nil else { session.show("This journey is no longer in your collection."); return }
        session.dismissMessage()
        switch layout {
        case .tabs:
            resolveWorkspace(TabShellCoordinator.self)?.openJourney(id)
        case .split:
            guard let split = resolveWorkspace(SplitShellCoordinator.self) else { return }
            split.selectSection(.saved)
            split.openJourney(id)
        }
    }

    /// Walks the tree through typed routes, including from the welcome screen.
    private func open(_ link: AtlasLink) {
        store.markStarted()
        session.dismissMessage()
        switch link {
        case let .place(id, highlights):
            switch layout {
            case .tabs:
                let explore = resolveWorkspace(TabShellCoordinator.self)?.selectFirstTab(.discover)
                explore?.popToRoot()
                let place = explore?.route(to: .place(id: id))
                if highlights { place?.showHighlights() }
            case .split:
                guard let split = resolveWorkspace(SplitShellCoordinator.self) else { return }
                split.selectSection(.discover)
                let place = split.setDetail(.place(id: id))
                if highlights { place?.showHighlights() }
                split.setPreferredCompactColumn(.detail)
            }
        }
    }

    /// Resolve the current shell; only replace the root when entering from
    /// Welcome. Replacing a split view during window startup also replaces
    /// the native toolbar host while it is being installed.
    ///
    /// `.workspace(layout:)` builds either shell, so it cannot be a typed
    /// route; the shell is read back from the hierarchy instead.
    private func resolveWorkspace<T: Coordinatable>(_ type: T.Type) -> T? {
        if let current = currentRoot as? T { return current }
        setRoot(.workspace(layout: layout))
        return currentRoot as? T
    }

    private var currentRoot: (any Coordinatable)? {
        hierarchySnapshot().first { $0.role == .root }?.coordinator
    }
}
