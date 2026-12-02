import SwiftUI
import Scaffolding

/// iPhone shell: the native tab bar, one flow coordinator per tab.
///
/// Covers all three tab shapes the macro tracks — coordinator + label,
/// coordinator + label + `TabRole`, and view-only + label (the dynamic
/// Stats tab).
@MainActor
@Observable
@Scaffoldable(codable: true)
final class MainTabCoordinator: @MainActor TabCoordinatable {
    var tabItems = TabItems<MainTabCoordinator>(
        tabs: [.today, .lists, .search, .playground, .settings]
    )

    let store: TodoStore

    init(store: TodoStore) {
        self.store = store
        refreshBadge()
        setTabAccessibilityIdentifier("tab.today", for: .today)
        setTabAccessibilityIdentifier("tab.lists", for: .lists)
        setTabAccessibilityIdentifier("tab.search", for: .search)
        setTabAccessibilityIdentifier("tab.playground", for: .playground)
        setTabAccessibilityIdentifier("tab.settings", for: .settings)
    }

    // MARK: Routes
    // The route table: one line per destination, with the bodies in
    // MainTabCoordinator+Factory.swift. These declarations have to stay in the class
    // body — @Scaffoldable scans only the class declaration, so a route
    // moved to an extension generates no case.
    // @Route names the tab's child, so `selectFirstTab(.today)`
    // returns a `TodayCoordinator?`.

    @Route func today() -> (TodayCoordinator, some View) { makeToday() }

    @Route func lists() -> (ListsCoordinator, some View) { makeLists() }

    @Route func search() -> (SearchCoordinator, some View, TabRole) { makeSearch() }

    @Route func playground() -> (PlaygroundCoordinator, some View) { makePlayground() }

    @Route func settings() -> (SettingsCoordinator, some View) { makeSettings() }

    @Route func stats() -> (any Coordinatable, some View) { makeStats() }

    @Route func statsLocked() -> some View { makeStatsLocked() }
}

// MARK: - Selection interception

extension MainTabCoordinator {
    /// Fires for UI-driven selection only — `selectFirstTab`,
    /// `select(index:)`, and deep links bypass it.
    func shouldSelect(tab: Destinations.Meta, isReselection: Bool) -> Bool {
        if isReselection {
            // Re-tap of the current tab pops its flow to the root; the
            // typed route returns that tab's child coordinator.
            switch tab {
            case .today: selectFirstTab(.today)?.popToRoot()
            case .lists: selectFirstTab(.lists)?.popToRoot()
            case .search: selectFirstTab(.search)?.popToRoot()
            case .playground: selectFirstTab(.playground)?.popToRoot()
            case .settings: selectFirstTab(.settings)?.popToRoot()
            default: break
            }
            return true // ignored for re-taps — there is no change to veto
        }
        if tab == .stats && store.completedCount == 0 {
            // Keep the current tab and explain why instead of switching.
            present(.statsLocked, as: .sheet)
            return false
        }
        return true
    }
}
