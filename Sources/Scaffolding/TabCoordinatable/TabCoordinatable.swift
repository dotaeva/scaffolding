//
//  TabCoordinatable.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 24.09.2025.
//

import SwiftUI
import Observation

/// A coordinator that renders a `TabView` whose tabs are destinations.
///
/// Each tab is a view or a child coordinator, usually a flow with its own
/// stack. Declare ``tabItems`` and tab routes that return content plus an
/// optional label or `TabRole`:
///
/// ```swift
/// @MainActor @Observable @Scaffoldable
/// final class MainTabCoordinator: @MainActor TabCoordinatable {
///     var tabItems = TabItems<MainTabCoordinator>(tabs: [.home, .settings])
///
///     @Route func home() -> (any Coordinatable, some View) {
///         (HomeCoordinator(), Label("Home", systemImage: "house"))
///     }
///     @Route func settings() -> (some View, some View) {
///         (SettingsView(), Label("Settings", systemImage: "gear"))
///     }
/// }
/// ```
///
/// Selecting a tab keeps its state; ``setTabs(_:)`` replaces it. Tab children
/// are structural and cannot dismiss themselves. See <doc:TabBars> and
/// <doc:DeepLinking>.
///
/// ## Topics
///
/// ### Selecting Tabs
///
/// - ``selectFirstTab(_:)``
/// - ``selectLastTab(_:)``
/// - ``select(index:)``
/// - ``select(index:expecting:)``
/// - ``select(id:)``
/// - ``select(id:expecting:)``
/// - ``shouldSelect(tab:isReselection:)``
///
/// ### Reading Selection
///
/// - ``selectedTabDestination``
/// - ``selectedTabIndex``
/// - ``isInTabItems(_:)``
/// - ``tabItems``
///
/// ### Adding and Removing Tabs
///
/// - ``appendTab(_:)``
/// - ``insertTab(_:at:)``
/// - ``removeFirstTab(_:)``
/// - ``removeLastTab(_:)``
/// - ``setTabs(_:)``
///
/// ### Tab Appearance and Accessibility
///
/// - ``setBadge(_:for:)-6aae0``
/// - ``setBadge(_:for:)-8l4hz``
/// - ``badge(for:)``
/// - ``setTabAccessibilityIdentifier(_:for:)``
/// - ``tabAccessibilityIdentifier(for:)``
/// - ``setTabBarVisibility(_:)``
///
/// ### Presenting and Receiving Results
///
/// - ``Coordinatable/present(_:as:policy:)``
/// - ``Coordinatable/present(_:as:policy:awaiting:)``
///
/// ### Closing Flows and Modals
///
/// - ``Coordinatable/dismissCoordinator()``
/// - ``Coordinatable/dismissCoordinator(returning:)``
/// - ``Coordinatable/dismissPresentedModal()``
/// - ``Coordinatable/cancelPendingModals()``
/// - ``Coordinatable/dismissModal()``
/// - ``Coordinatable/dismissAllModals()``
/// - ``Coordinatable/isPresentingModal``
/// - ``Coordinatable/pendingModalCount``
///
/// ### Transition Animation
///
/// - ``setTransitionAnimation(_:)``
///
/// ### Type-Erased State
///
/// - ``anyTabItems``
@MainActor
public protocol TabCoordinatable: Coordinatable where ViewType == TabCoordinatableView {
    /// The container holding this coordinator's tabs, selection, and modal requests.
    var tabItems: TabItems<Self> { get }

    /// The tab container as a read-only, type-erased value, with initial tabs resolved.
    var anyTabItems: any AnyTabItems { get }

    /// Decides whether a user tap selects `tab`.
    ///
    /// Return `false` to keep the current tab — for example, to present a login
    /// sheet instead. To redirect, select another tab inside the hook and return
    /// `false`.
    ///
    /// A tap on the already-selected tab calls the hook with
    /// `isReselection == true` and ignores the return value. Use it for
    /// pop-to-root or scroll-to-top.
    ///
    /// Programmatic selection, such as ``selectFirstTab(_:)``, bypasses the hook.
    /// The default implementation returns `true`. See <doc:TabBars#Intercept-taps>.
    ///
    /// - Parameters:
    ///   - tab: The tapped tab's case.
    ///   - isReselection: Whether the tab is already selected.
    /// - Returns: Whether to select the tab. Ignored on reselection.
    func shouldSelect(tab: Destinations.Meta, isReselection: Bool) -> Bool
}

@MainActor
public extension TabCoordinatable {
    func shouldSelect(tab: Destinations.Meta, isReselection: Bool) -> Bool {
        true
    }
}

@MainActor
public extension TabCoordinatable {
    var _dataId: ObjectIdentifier {
        tabItems.id
    }

    var anyTabItems: any AnyTabItems {
        tabItems.setup(for: self)
        return tabItems
    }

    /// The rendered tab coordinator and everything below it.
    ///
    /// Show the top-level coordinator's `view` once, usually in a `WindowGroup`.
    /// Child coordinators render through their parent.
    var view: TabCoordinatableView {
        tabItems.setup(for: self)
        return .init(coordinator: self)
    }

    var parent: (any Coordinatable)? {
        tabItems.parent
    }

    var hasLayerNavigationCoordinatable: Bool {
        tabItems.hasLayerNavigationCoordinator
    }

    /// Shows or hides the native tab bar.
    ///
    /// Takes effect on iOS, iPadOS, and Mac Catalyst. Hide it when you render a
    /// custom bar; see <doc:TabBars#Build-a-custom-bar>.
    ///
    /// - Parameter value: `.automatic`, `.visible`, or `.hidden`.
    func setTabBarVisibility(_ value: Visibility) {
        tabItems.tabBarVisibility = value
    }
}

@MainActor
extension TabCoordinatable {
    var selectedTabBinding: Binding<UUID?> {
        Binding(
            get: { self.tabItems.selectedTab },
            set: { newValue in
                let current = self.tabItems.selectedTab

                guard newValue != current else {
                    // Re-tap of the already-selected tab: there is no
                    // change to veto, but surface the event to the hook.
                    if let id = newValue,
                       let meta = self.tabItems.tabs.first(where: { $0.id == id })?.meta as? Destinations.Meta {
                        _ = self.shouldSelect(tab: meta, isReselection: true)
                    }
                    return
                }

                if let id = newValue,
                   let meta = self.tabItems.tabs.first(where: { $0.id == id })?.meta as? Destinations.Meta,
                   !self.shouldSelect(tab: meta, isReselection: false) {
                    // Rejected. Unless the hook redirected the selection
                    // itself, re-assert the current tab — the write fires
                    // an observation change so the TabView snaps back.
                    if self.tabItems.selectedTab == current {
                        self.tabItems.selectedTab = current
                    }
                    return
                }

                self.tabItems.selectedTab = newValue
            }
        )
    }
}

@MainActor
public extension TabCoordinatable {
    /// Selects the first tab whose case matches `tab`.
    ///
    /// Does nothing when no tab matches. Bypasses
    /// ``shouldSelect(tab:isReselection:)``.
    ///
    /// - Parameter tab: The tab case to select.
    /// - Returns: `self` for chaining.
    @_disfavoredOverload
    @discardableResult
    func selectFirstTab(_ tab: Destinations.Meta) -> Self {
        let _ = tabItems.select(first: tab)
        return self
    }

    /// Selects the last tab whose case matches `tab`.
    ///
    /// Does nothing when no tab matches. Bypasses
    /// ``shouldSelect(tab:isReselection:)``.
    ///
    /// - Parameter tab: The tab case to select.
    /// - Returns: `self` for chaining.
    @_disfavoredOverload
    @discardableResult
    func selectLastTab(_ tab: Destinations.Meta) -> Self {
        let _ = tabItems.select(last: tab)
        return self
    }

    /// Selects the tab at a zero-based position.
    ///
    /// Does nothing when `index` is out of range. Bypasses
    /// ``shouldSelect(tab:isReselection:)``.
    ///
    /// - Parameter index: The tab's position.
    /// - Returns: `self` for chaining.
    @discardableResult
    func select(index: Int) -> Self {
        let _ = tabItems.select(index)
        return self
    }

    /// Selects the tab with the given destination identifier.
    ///
    /// Does nothing when no tab has `id`. Bypasses
    /// ``shouldSelect(tab:isReselection:)``.
    ///
    /// - Parameter id: A tab's ``Destination/id``.
    /// - Returns: `self` for chaining.
    @discardableResult
    func select(id: UUID) -> Self {
        let _ = tabItems.select(id)
        return self
    }

    /// Replaces every tab with fresh destinations.
    ///
    /// The old tabs are torn down: their navigation state, badges, and
    /// identifiers are discarded, and awaiting callers inside them resume with
    /// `nil`. The first new tab is selected. To keep a tab's history, select it
    /// instead.
    ///
    /// Cases unavailable on the current OS are left out, as they are in the
    /// initializer. When none of the requested cases is available, the
    /// existing tabs stay.
    ///
    /// - Parameter tabs: The new tab cases, in display order.
    /// - Returns: `self` for chaining.
    @discardableResult
    func setTabs(_ tabs: [Destinations]) -> Self {
        let available = tabs.filter(\.isAvailable)
        guard !available.isEmpty || tabs.isEmpty else { return self }
        tabItems.setTabs(available.map(makeTab))
        return self
    }

    /// Adds a tab at the end.
    ///
    /// Selects it when no tab is selected.
    ///
    /// - Parameter tab: The tab case to add.
    /// - Returns: `self` for chaining.
    @_disfavoredOverload
    @discardableResult
    func appendTab(_ tab: Destinations) -> Self {
        _ = addTab(tab, at: nil)
        return self
    }

    /// Inserts a tab at a position.
    ///
    /// Selects it when no tab is selected.
    ///
    /// - Parameters:
    ///   - tab: The tab case to insert.
    ///   - index: The position, clamped to the valid range.
    /// - Returns: `self` for chaining.
    @_disfavoredOverload
    @discardableResult
    func insertTab(_ tab: Destinations, at index: Int) -> Self {
        _ = addTab(tab, at: index)
        return self
    }

    /// Removes the first tab whose case matches `meta`.
    ///
    /// The removed tab is torn down, and awaiting callers inside it resume with
    /// `nil`. If it was selected, the next tab is selected, or the previous one
    /// when it was last. Does nothing when no tab matches.
    ///
    /// - Parameter meta: The tab case to remove.
    /// - Returns: `self` for chaining.
    @discardableResult
    func removeFirstTab(_ meta: Destinations.Meta) -> Self {
        tabItems.setup(for: self)
        tabItems.removeFirstTab(meta)
        return self
    }

    /// Removes the last tab whose case matches `meta`.
    ///
    /// The removed tab is torn down, and awaiting callers inside it resume with
    /// `nil`. If it was selected, the next tab is selected, or the previous one
    /// when it was last. Does nothing when no tab matches.
    ///
    /// - Parameter meta: The tab case to remove.
    /// - Returns: `self` for chaining.
    @discardableResult
    func removeLastTab(_ meta: Destinations.Meta) -> Self {
        tabItems.setup(for: self)
        tabItems.removeLastTab(meta)
        return self
    }

    /// Sets or clears the badge on the first tab whose case matches `tab`.
    ///
    /// ```swift
    /// tabs.setBadge("New", for: .inbox)
    /// tabs.setBadge(nil, for: .inbox)   // clear
    /// ```
    ///
    /// The tab keeps its content and state. Does nothing when no tab matches.
    /// Badges do not render on tvOS or watchOS.
    ///
    /// - Parameters:
    ///   - value: The badge text, or `nil` to clear it.
    ///   - tab: The tab case.
    /// - Returns: `self` for chaining.
    @discardableResult
    func setBadge(_ value: String?, for tab: Destinations.Meta) -> Self {
        if let index = firstTabIndex(tab) { tabItems.tabs[index].badge = value }
        return self
    }

    /// Sets a numeric badge on the first tab whose case matches `tab`.
    ///
    /// A count of `0` clears the badge, as SwiftUI's `badge(_:)` does.
    ///
    /// - Parameters:
    ///   - count: The badge count; `0` clears it.
    ///   - tab: The tab case.
    /// - Returns: `self` for chaining.
    @discardableResult
    func setBadge(_ count: Int, for tab: Destinations.Meta) -> Self {
        setBadge(count == 0 ? nil : String(count), for: tab)
    }

    /// Returns the badge on the first tab whose case matches `tab`.
    ///
    /// Returns `nil` when that tab has no badge or no tab matches.
    func badge(for tab: Destinations.Meta) -> String? {
        firstTabIndex(tab).flatMap { tabItems.tabs[$0].badge }
    }

    /// Sets or clears the accessibility identifier on the first tab whose case
    /// matches `tab`.
    ///
    /// The identifier reaches the native tab bar item, so UI tests can find the
    /// tab regardless of its localized label. An identifier on the label view
    /// does not.
    ///
    /// ```swift
    /// tabs.setTabAccessibilityIdentifier("tab.home", for: .home)
    /// ```
    ///
    /// With a custom bar, apply ``tabAccessibilityIdentifier(for:)`` to your own
    /// button. Does nothing when no tab matches.
    ///
    /// - Parameters:
    ///   - identifier: The identifier, or `nil` to clear it.
    ///   - tab: The tab case.
    /// - Returns: `self` for chaining.
    @discardableResult
    func setTabAccessibilityIdentifier(_ identifier: String?, for tab: Destinations.Meta) -> Self {
        if let index = firstTabIndex(tab) { tabItems.tabs[index].accessibilityIdentifier = identifier }
        return self
    }

    /// Returns the accessibility identifier on the first tab whose case matches
    /// `tab`.
    ///
    /// Returns `nil` when that tab has none or no tab matches.
    func tabAccessibilityIdentifier(for tab: Destinations.Meta) -> String? {
        firstTabIndex(tab).flatMap { tabItems.tabs[$0].accessibilityIdentifier }
    }

    /// The position of the selected tab, or `nil` when there are no tabs.
    ///
    /// Resolves the initial tabs if needed, so it is valid before the first render.
    var selectedTabIndex: Int? {
        _resolvedTabItems.tabs.firstIndex { $0.id == tabItems.selectedTab }
    }

    /// The case of the selected tab, or `nil` when there are no tabs.
    ///
    /// Compare it directly: `selectedTabDestination == .home`. Resolves the
    /// initial tabs if needed.
    var selectedTabDestination: Destinations.Meta? {
        guard let index = selectedTabIndex else { return nil }
        return tabItems.tabs[index].meta as? Destinations.Meta
    }

    /// Returns whether any tab has the case `meta`.
    func isInTabItems(_ meta: Destinations.Meta) -> Bool {
        firstTabIndex(meta) != nil
    }
}

@MainActor
extension TabCoordinatable {
    /// The first tab built from `meta`. Resolves the initial tabs, so it is
    /// valid before the first render.
    private func firstTabIndex(_ meta: Destinations.Meta) -> Int? {
        tabItems.setup(for: self)
        return tabItems.tabs.firstIndex { $0.matches(meta) }
    }

    /// Builds a tab destination attached to this coordinator.
    func makeTab(_ route: Destinations) -> Destination {
        tabItems.setup(for: self)
        let tab = route.resolvedValue(for: self)
        tab.coordinatable?.attach(to: self, navigationLayer: hasLayerNavigationCoordinatable, presentation: tabItems.presentedAs)
        return tab
    }

    /// Adds a tab at `index`, or at the end for `nil`. Returns `nil` when
    /// the route is unavailable on this OS.
    func addTab(_ route: Destinations, at index: Int?) -> Destination? {
        guard route.isAvailable else { return nil }
        return tabItems.insertTab(makeTab(route), at: index)
    }
}

// MARK: - Typed child resolution

@MainActor
public extension TabCoordinatable {
    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _selectFirstTab<T: Coordinatable>(
        _ tab: Destinations.Meta,
        expecting coordinatorType: T.Type
    ) -> T? {
        _ = _resolvedTabItems // resolve tabs so cold-launch deep links work
        return tabItems.select(first: tab)?.coordinatable as? T
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _selectLastTab<T: Coordinatable>(
        _ tab: Destinations.Meta,
        expecting coordinatorType: T.Type
    ) -> T? {
        _ = _resolvedTabItems // resolve tabs so cold-launch deep links work
        return tabItems.select(last: tab)?.coordinatable as? T
    }

    /// Selects the tab at `index` and returns its child as `T`, or `nil` for a
    /// view route or another type. The navigation happens either way.
    ///
    /// Returns `nil` and changes nothing when `index` is out of range.
    func select<T: Coordinatable>(
        index: Int,
        expecting coordinatorType: T.Type
    ) -> T? {
        _ = _resolvedTabItems // resolve tabs so cold-launch deep links work
        return tabItems.select(index)?.coordinatable as? T
    }

    /// Selects the tab with `id` and returns its child as `T`, or `nil` for a
    /// view route or another type. The navigation happens either way.
    ///
    /// Returns `nil` and changes nothing when no tab has `id`.
    func select<T: Coordinatable>(
        id: UUID,
        expecting coordinatorType: T.Type
    ) -> T? {
        _ = _resolvedTabItems // resolve tabs so cold-launch deep links work
        return tabItems.select(id)?.coordinatable as? T
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _appendTab<T: Coordinatable>(
        _ tab: Destinations,
        expecting coordinatorType: T.Type
    ) -> T? {
        addTab(tab, at: nil)?.coordinatable as? T
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _insertTab<T: Coordinatable>(
        _ tab: Destinations,
        at index: Int,
        expecting coordinatorType: T.Type
    ) -> T? {
        addTab(tab, at: index)?.coordinatable as? T
    }
}

/// Invisible helper that observes tab badges from its own view node and
/// bumps ``TabCoordinatableView``'s local state when they change.
///
/// `TabView` (iOS 26) does not reliably re-evaluate the tab container's
/// body when a badge mutates on the observable ``TabItems`` — writes after
/// the first couple of renders stop invalidating it. Views in the content
/// hierarchy keep observing correctly, so this node re-renders on every
/// badge change and converts it into a `@State` write, which SwiftUI always
/// honors with a re-render of the owning view.
private struct TabMetadataSync: View {
    let coordinator: any TabCoordinatable
    @Binding var trigger: Int

    private var metadata: [[String?]] {
        coordinator._resolvedTabItems.tabs.map { [$0.badge, $0.accessibilityIdentifier] }
    }

    var body: some View {
        Color.clear
            .onChange(of: metadata) {
                trigger &+= 1
            }
    }
}

/// The view a ``TabCoordinatable`` renders.
///
/// Get it from ``Coordinatable/view``; don't create it directly.
public struct TabCoordinatableView: CoordinatableView {
    private let _coordinator: any TabCoordinatable

    /// Bumped by ``TabMetadataSync`` whenever a tab badge changes. `TabView`
    /// does not reliably re-evaluate this view's body when a badge mutates
    /// on the observable ``TabItems`` (observed on iOS 26); state changes
    /// always invalidate, so this guarantees the new badge is applied.
    @State private var metadataRefreshTrigger = 0

    public var coordinator: any Coordinatable {
        _coordinator
    }

    init(coordinator: any TabCoordinatable) {
        self._coordinator = coordinator
    }

    private func tabView() -> some View {
        TabView(selection: _coordinator.selectedTabBinding) {
            // Metadata updates must preserve the lifetime of the tab content.
            ForEach(_coordinator._resolvedTabItems.tabs) { tab in
                Tab(value: tab.id, role: tab.tabRole) {
                    wrappedView(tab)
                        .environmentCoordinatable(_coordinator)
#if os(iOS)
                        .background(NativeTabMetadata(coordinator: _coordinator).frame(width: 0, height: 0))
                        .toolbar(_coordinator._resolvedTabItems.tabBarVisibility, for: .tabBar)
#endif
                } label: {
                    if let tabItem = tab.tabItem {
                        AnyView(tabItem)
                    }
                }
                // With the Tab builder API the badge must be applied to the
                // TabContent, not the content view — the view-level modifier
                // is ignored inside `Tab { }`.
#if !os(tvOS) && !os(watchOS)
                .badge(tab.badge.map(Text.init))
#endif
                // Likewise for the accessibility identifier: only the
                // TabContent modifier reaches the rendered tab bar item.
                .accessibilityIdentifier(
                    tab.accessibilityIdentifier ?? "",
                    isEnabled: tab.accessibilityIdentifier != nil
                )
            }
        }
        .background(TabMetadataSync(coordinator: _coordinator, trigger: $metadataRefreshTrigger))
    }

    public var body: some View {
        // Reading the value registers this body as a dependency. Passing only
        // its Binding to TabMetadataSync does not subscribe to state changes.
        let _ = metadataRefreshTrigger
        _coordinator.customize(
            AnyView(
                tabView()
            )
        )
        .applyContainerModals(
            destinations: _coordinator._resolvedTabItems.modals,
            onDismissSheet: { id in (_coordinator as any Coordinatable).removeContainerModal(id: id, type: .sheet) },
            onDismissFullScreenCover: { id in (_coordinator as any Coordinatable).removeContainerModal(id: id, type: .fullScreenCover) },
            modalContent: wrappedView
        )
        .environmentCoordinatable(coordinator)
        .id(_coordinator._resolvedTabItems.id)
    }
}

@MainActor
extension TabCoordinatable {
    var _tabItems: any _MutableTabItems { tabItems }
    var _resolvedTabItems: any _MutableTabItems {
        tabItems.setup(for: self)
        return tabItems
    }
}

@MainActor
public extension TabCoordinatable {
    /// Sets the default animation for this coordinator's navigation changes. Pass `nil` to disable it.
    func setTransitionAnimation(_ animation: Animation?) { tabItems.animation = animation }
}
