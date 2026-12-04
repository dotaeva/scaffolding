import SwiftUI
import Scaffolding

/// Root of the tree. A `RootCoordinatable` swaps the whole hierarchy
/// atomically — onboarding ↔ main — with no "back" between the two.
///
/// It is also the app's composition root: it owns the store and builds the
/// shell that suits the device.
@MainActor
@Observable
@Scaffoldable(codable: true)
final class AppCoordinator: @MainActor RootCoordinatable {
    var root = Root<AppCoordinator>(root: .onboarding)

    /// Domain state.
    let store: TodoStore

    /// Tabs on iPhone, three columns on iPad/Mac.
    let layout: MainLayout

    init(store: TodoStore = TodoStore(), layout: MainLayout = .current) {
        self.store = store
        self.layout = layout
        // Default animation for every root swap; setRoot(_:animation:)
        // overrides it per call.
        setTransitionAnimation(.smooth(duration: 0.3))
    }

    // MARK: Routes
    // The route table: one line per destination, with the bodies in
    // AppCoordinator+Factory.swift. These declarations have to stay in the class
    // body — @Scaffoldable scans only the class declaration, so a route
    // moved to an extension generates no case.

    @Route func onboarding() -> OnboardingCoordinator { makeOnboarding() }

    // One route per shell: a route names the coordinator it builds, so
    // `setRoot(.tabs)` and `setRoot(.split)` each hand back their shell.
    @Route func tabs() -> MainTabCoordinator { makeTabs() }

    @Route func split() -> MainSplitCoordinator { makeSplit() }

    @Route func hierarchy() -> some View { makeHierarchy() }
}

// MARK: - Root swaps

extension AppCoordinator {
    func finishOnboarding() {
        showShell()
    }

    /// Whether either shell is the root, as opposed to onboarding.
    var isShowingShell: Bool { isRoot(.tabs) || isRoot(.split) }

    /// Swaps in the shell that suits the device.
    func showShell() {
        switch layout {
        case .tabs: setRoot(.tabs)
        case .split: setRoot(.split)
        }
    }

    /// Settings → "Restart Onboarding", reached with `ancestor(ofType:)`
    /// from a coordinator deep in the tree.
    func restartOnboarding() {
        setRoot(.onboarding, animation: .easeInOut(duration: 0.25))
    }
}

// MARK: - Root modal

extension AppCoordinator {
    /// The coordinator-tree inspector: device shake on iOS (⌃⌘Z in the
    /// simulator), ⇧⌘D on macOS. Presented on the root, so it works from
    /// any tab, column, or flow.
    func showHierarchy() {
        present(.hierarchy, as: .sheet, policy: .distinct)
    }
}

// MARK: - Menu commands (macOS)

extension AppCoordinator {
    /// ⌘N has no view context to route from, so it looks the live shell up
    /// in the public hierarchy snapshot — which never materialises
    /// anything — instead of the app holding a child reference.
    func newTodoCommand() {
        shell(MainSplitCoordinator.self)?.addTodo()
        shell(MainTabCoordinator.self)?.addTodo()
    }

    func shell<T: Coordinatable>(_ type: T.Type) -> T? {
        hierarchySnapshot().compactMap { $0.coordinator as? T }.first
    }
}

// MARK: - Chrome

extension AppCoordinator {
    func customize(_ view: AnyView) -> some View {
        view.tint(.blue)
    }
}
