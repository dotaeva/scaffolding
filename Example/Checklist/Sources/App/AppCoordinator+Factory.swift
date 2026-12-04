import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension AppCoordinator {
    func makeOnboarding() -> OnboardingCoordinator {
        // Result delivery: the presenter installs the completion at
        // construction time; the child never reaches back up the tree.
        OnboardingCoordinator(store: store) { [weak self] in
            self?.finishOnboarding()
        }
    }

    func makeTabs() -> MainTabCoordinator { MainTabCoordinator(store: store) }

    func makeSplit() -> MainSplitCoordinator { MainSplitCoordinator(store: store) }

    /// View-only route, presented above whatever the current root is.
    func makeHierarchy() -> some View {
        // One detent keeps the tree inspector from resizing while scrolling.
        HierarchySheet().presentationDetents([.large])
    }
}
