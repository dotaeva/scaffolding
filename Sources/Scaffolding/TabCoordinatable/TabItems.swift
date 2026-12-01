//
//  TabItems.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 26.09.2025.
//

import SwiftUI
import Observation

/// A read-only, type-erased view of a ``TabItems`` container.
///
/// Change tabs and selection through the owning ``TabCoordinatable``.
@MainActor
public protocol AnyTabItems: AnyObject, CoordinatableData where Coordinator: TabCoordinatable {
    /// The tab destinations, in display order.
    var tabs: [Destination] { get }
    /// The identifier of the selected tab, or `nil` before the tabs resolve or when there are none.
    var selectedTab: UUID? { get }
    /// The native tab bar's visibility.
    var tabBarVisibility: Visibility { get }
    /// The presentation style inherited from the parent, or `nil`.
    var presentedAs: PresentationType? { get }
    /// This coordinator's modal requests, visible and queued.
    var modals: [Destination] { get }
}

/// The observable state of a ``TabCoordinatable``: its tabs, selection, bar
/// visibility, and modal requests.
///
/// Declare it as a `var` and seed it through the initializer. Change it through
/// the coordinator's methods; never replace a live container.
///
/// ```swift
/// var tabItems = TabItems<MainTabCoordinator>(
///     tabs: [.home, .profile, .settings],
///     selectedIndex: 1
/// )
/// ```
///
/// The initial tabs resolve on first use: rendering, navigation, or a query.
@MainActor
@Observable
public class TabItems<Coordinator: TabCoordinatable>: AnyTabItems {
    /// The coordinator that hosts this one, or `nil` at the top level.
    public internal(set) weak var parent: (any Coordinatable)?
    /// Whether an enclosing flow provides the navigation stack.
    public internal(set) var hasLayerNavigationCoordinator: Bool = false
    /// The presentation style inherited from the parent, or `nil`.
    public internal(set) var presentedAs: PresentationType?
    /// This coordinator's modal requests, visible and queued.
    public internal(set) var modals: [Destination] = []

    /// The tab destinations, in display order.
    public internal(set) var tabs: [Destination] = .init()
    /// The identifier of the selected tab, or `nil` before the tabs resolve or when there are none.
    public internal(set) var selectedTab: UUID? = nil

    /// The native tab bar's visibility.
    public internal(set) var tabBarVisibility: Visibility = .automatic
    /// The default animation for navigation changes. Set it with ``TabCoordinatable/setTransitionAnimation(_:)``.
    public internal(set) var animation: Animation? = .default

    private(set) var isSetup: Bool = false
    private var initialTabs: [Coordinator.Destinations] = .init()

    private var pendingSelectionIndex: Int? = nil
    private var pendingSelectionFirstMeta: Coordinator.Destinations.Meta? = nil
    private var pendingSelectionLastMeta: Coordinator.Destinations.Meta? = nil

    /// Creates the container with its initial tabs.
    ///
    /// - Parameters:
    ///   - tabs: The tab cases, in display order. Cases unavailable on the
    ///     current OS are left out.
    ///   - selectedIndex: The initially selected position among the available
    ///     tabs. `nil` or an out-of-range index selects the first tab.
    ///   - visibility: The native tab bar's initial visibility.
    public init(
        tabs: [Coordinator.Destinations],
        selectedIndex: Int? = nil,
        visibility: Visibility = .automatic
    ) {
        // An unavailable route has no destination to build; resolving one
        // would trap in the generated factory.
        self.initialTabs = tabs.filter(\.isAvailable)
        self.pendingSelectionIndex = selectedIndex
        self.tabBarVisibility = visibility
    }

    func setup(for coordinator: Coordinator) {
        guard !isSetup else { return }
        isSetup = true
        self.tabs = initialTabs.map {
            var tab = $0.resolvedValue(for: coordinator)
            tab.coordinatable?.attach(to: coordinator, navigationLayer: hasLayerNavigationCoordinator, presentation: presentedAs)
            tab.pushType = presentedAs
            return tab
        }

        if let pendingSelectionFirstMeta, let tab = tabs.first(where: { $0.matches(pendingSelectionFirstMeta) }) {
            selectedTab = tab.id
        } else if let pendingSelectionLastMeta, let tab = tabs.last(where: { $0.matches(pendingSelectionLastMeta) }) {
            selectedTab = tab.id
        } else if let pendingSelectionIndex, tabs.indices.contains(pendingSelectionIndex) {
            selectedTab = tabs[pendingSelectionIndex].id
        } else {
            selectedTab = tabs.first?.id
        }

        pendingSelectionIndex = nil
        pendingSelectionFirstMeta = nil
        pendingSelectionLastMeta = nil
        initialTabs = []
    }
}

extension TabItems {
    func select(first tab: Coordinator.Destinations.Meta) -> Destination? {
        guard isSetup else {
            guard initialTabs.contains(where: { $0.meta == tab }) else { return nil }
            pendingSelectionFirstMeta = tab
            pendingSelectionLastMeta = nil
            pendingSelectionIndex = nil
            return nil
        }
        return select(tabs.first { $0.matches(tab) })
    }

    func select(last tab: Coordinator.Destinations.Meta) -> Destination? {
        guard isSetup else {
            guard initialTabs.contains(where: { $0.meta == tab }) else { return nil }
            pendingSelectionLastMeta = tab
            pendingSelectionFirstMeta = nil
            pendingSelectionIndex = nil
            return nil
        }
        return select(tabs.last { $0.matches(tab) })
    }

    func select(_ index: Int) -> Destination? {
        guard isSetup else {
            if initialTabs.indices.contains(index) {
                pendingSelectionIndex = index
                pendingSelectionFirstMeta = nil
                pendingSelectionLastMeta = nil
            }
            return nil
        }
        return select(tabs.indices.contains(index) ? tabs[index] : nil)
    }

    func select(_ id: UUID) -> Destination? {
        // Destination IDs do not exist until setup, so a cold ID lookup
        // cannot match and must leave any pending selection intact.
        guard isSetup else { return nil }
        return select(tabs.first { $0.id == id })
    }

    private func select(_ tab: Destination?) -> Destination? {
        guard let tab else { return nil }
        withScaffoldingAnimation(animation) { selectedTab = tab.id }
        return tab
    }

    /// Tabs arrive attached to the coordinator; an inherited presentation
    /// only fills in for a destination that has none of its own.
    private func adopting(_ tab: Destination) -> Destination {
        var tab = tab
        if tab.pushType == nil { tab.pushType = presentedAs }
        return tab
    }

    func setTabs(_ tabs: [Destination]) {
        let removed = self.tabs.filter { old in !tabs.contains { $0.id == old.id } }
        withScaffoldingAnimation(animation) {
            self.tabs = tabs.map(adopting)
            if !self.tabs.contains(where: { $0.id == selectedTab }) {
                self.selectedTab = self.tabs.first?.id
            }
        }
        resolveDismissals(removed)
    }

    /// Inserts at `index`, clamped to the valid range; `nil` appends.
    func insertTab(_ tab: Destination, at index: Int? = nil) -> Destination {
        let tab = adopting(tab)
        withScaffoldingAnimation(animation) {
            tabs.insert(tab, at: index.map { max(0, min($0, tabs.count)) } ?? tabs.count)
            if selectedTab == nil {
                selectedTab = tab.id
            }
        }
        return tab
    }

    func removeFirstTab(_ meta: Coordinator.Destinations.Meta) {
        removeTab(at: tabs.firstIndex { $0.matches(meta) })
    }

    func removeLastTab(_ meta: Coordinator.Destinations.Meta) {
        removeTab(at: tabs.lastIndex { $0.matches(meta) })
    }

    private func removeTab(at index: Int?) {
        guard let index else { return }
        let removedTab = withScaffoldingAnimation(animation) {
            let removed = tabs.remove(at: index)
            if selectedTab == removed.id {
                selectedTab = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id
            }
            return removed
        }
        removedTab.resolveDismissal()
    }
}

@MainActor
protocol _MutableTabItems: AnyTabItems, _MutableCoordinatableData {
    var tabs: [Destination] { get set }
    var selectedTab: UUID? { get set }
    var tabBarVisibility: Visibility { get set }
    var modals: [Destination] { get set }
}

extension TabItems: _MutableTabItems {
    var kindLabel: String { "tab" }

    var structure: [(role: HierarchyRole, destination: Destination)] {
        tabs.enumerated().map { index, tab in
            (.tab(index: index, isSelected: tab.id == selectedTab), tab)
        }
    }

    func updateStructure(_ transform: (Destination) -> Destination) {
        tabs = tabs.map(transform)
    }

    func structuralNavigationLayer(inherited: Bool) -> Bool { inherited }

    var structuralChildDismissesOwner: Bool { false }

    var forwardedDestination: Destination? {
        tabs.first { $0.id == selectedTab }
    }

    var entries: [Destination] {
        get { modals }
        set { modals = newValue }
    }
}
