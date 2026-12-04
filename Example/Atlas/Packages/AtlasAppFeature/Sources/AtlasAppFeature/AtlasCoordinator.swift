import SwiftUI
import Scaffolding
import AtlasDomain
import AtlasDesign
import AtlasWelcome
import AtlasShell

/// The composition root. Feature modules depend on its capabilities, never its type.
@MainActor @Observable @Scaffoldable(codable: true)
public final class AtlasCoordinator: RootCoordinatable, AtlasSessionActions {
    public var root = Root<AtlasCoordinator>(root: .welcome)
    public let store: AtlasStore
    public let session: AtlasSessionContext
    public internal(set) var layout: AtlasLayout
    public internal(set) var checkpointData: Data?
    var didBootstrap = false

    public init(layout: AtlasLayout = .tabs, store: AtlasStore = AtlasStore()) {
        self.layout = layout
        self.store = store
        self.session = AtlasSessionContext(store: store)
        self.session.actions = self
    }

    @Route func welcome() -> WelcomeCoordinator { .init(session: self) }

    // One route per shell: a route names the coordinator it builds, so
    // `setRoot` hands the shell back.
    @Route func tabWorkspace() -> TabShellCoordinator {
        .init(store: store, session: self, context: session)
    }

    @Route func splitWorkspace() -> SplitShellCoordinator {
        .init(store: store, session: self, context: session)
    }
}

extension AtlasCoordinator {
    public var hierarchyDescription: String { debugHierarchy() }
    public var hasCheckpoint: Bool { checkpointData != nil }

    public func startExploring() {
        store.markStarted()
        session.dismissMessage()
        showWorkspace()
    }

    /// Whether either shell is the root, as opposed to Welcome.
    public var isShowingWorkspace: Bool { isRoot(.tabWorkspace) || isRoot(.splitWorkspace) }

    /// Replaces the root with a fresh shell for the current layout.
    func showWorkspace() {
        switch layout {
        case .tabs: setRoot(.tabWorkspace)
        case .split: setRoot(.splitWorkspace)
        }
    }
    public func restartWelcome() { session.dismissMessage(); setRoot(.welcome) }
    public func switchLayout(_ layout: AtlasLayout) {
        self.layout = layout
        startExploring()
        session.show("Layout changed. Your collection is saved automatically.")
    }

    public func customize(_ view: AnyView) -> some View {
        view
            .environment(\.atlasSession, session)
            .onChange(of: store.persistenceError, initial: true) { _, error in
                if let error { self.session.show(error) }
            }
    }
}

