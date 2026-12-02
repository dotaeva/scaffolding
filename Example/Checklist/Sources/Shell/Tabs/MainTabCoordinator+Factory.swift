import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension MainTabCoordinator {
    func makeToday() -> (TodayCoordinator, some View) {
        (TodayCoordinator(store: store), Label("Today", systemImage: "calendar"))
    }

    func makeLists() -> (ListsCoordinator, some View) {
        (ListsCoordinator(store: store), Label("Lists", systemImage: "list.bullet"))
    }

    /// The three-element tuple adds a `TabRole` — Search becomes the
    /// system search tab.
    func makeSearch() -> (SearchCoordinator, some View, TabRole) {
        (SearchCoordinator(store: store), Label("Search", systemImage: "magnifyingglass"), .search)
    }

    /// The navigation playground, a first-class tab.
    func makePlayground() -> (PlaygroundCoordinator, some View) {
        (PlaygroundCoordinator(), Label("Playground", systemImage: "arrow.triangle.branch"))
    }

    func makeSettings() -> (SettingsCoordinator, some View) {
        (SettingsCoordinator(store: store), Label("Settings", systemImage: "gearshape"))
    }

    /// Added and removed at runtime from Settings.
    func makeStats() -> (any Coordinatable, some View) {
        (StatsCoordinator(store: store), Label("Stats", systemImage: "chart.bar.fill"))
    }

    /// Presented above the whole `TabView` when `shouldSelect` vetoes Stats.
    func makeStatsLocked() -> some View {
        StatsLockedSheet().presentationDetents([.medium])
    }
}
