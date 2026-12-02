import SwiftUI
import Testing
import Scaffolding
import ScaffoldingTesting

@MainActor @Observable @Scaffoldable
private final class AvailabilitySeedFlow: FlowCoordinatable {
    var stack: FlowStack<AvailabilitySeedFlow>
    var builtIDs: [Int] = []

    init(pushing path: [Destinations]) {
        stack = .init(root: .home, pushing: path)
    }

    @Route func home() -> some View { EmptyView() }
    @Route func detail(id: Int) -> some View {
        builtIDs.append(id)
        return EmptyView()
    }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, macCatalyst 99, *)
    @Route func future(id: Int) -> some View {
        builtIDs.append(id)
        return EmptyView()
    }
}

@MainActor @Suite("Seeded route availability")
struct SeededRouteAvailabilityTests {
    @Test func unavailablePushesAreSkippedWithoutReorderingAvailableRoutes() {
        let flow = AvailabilitySeedFlow(pushing: [
            .future(id: 99), .detail(id: 1), .future(id: 100), .detail(id: 2)
        ]).activated()
        #expect(flow.depth == 2)
        #expect(flow.builtIDs == [1, 2])
        #expect(flow.count(of: .future) == 0)
        #expect(flow.topDestination == .detail)

        _ = flow.activated()
        #expect(flow.builtIDs == [1, 2])
    }

    @Test func entirelyUnavailablePathKeepsTheRootAndAllowsLaterNavigation() {
        let flow = AvailabilitySeedFlow(pushing: [.future(id: 99)]).activated()
        #expect(flow.depth == 0)
        #expect(flow.topDestination == .home)
        #expect(flow.builtIDs.isEmpty)
        flow.route(to: .future(id: 100))
        #expect(flow.depth == 0)
        flow.route(to: .detail(id: 1))
        #expect(flow.depth == 1)
        #expect(flow.builtIDs == [1])
    }
}

@MainActor @Observable @Scaffoldable
private final class AvailabilitySeedTabs: TabCoordinatable {
    var tabItems: TabItems<AvailabilitySeedTabs>

    init(tabs: [Destinations], selectedIndex: Int? = nil) {
        tabItems = .init(tabs: tabs, selectedIndex: selectedIndex)
    }

    @Route func home() -> some View { EmptyView() }
    @Route func detail(id: Int) -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, macCatalyst 99, *)
    @Route func future(id: Int) -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
private final class AvailabilitySeedRoot: RootCoordinatable {
    var root: Root<AvailabilitySeedRoot>
    init(root: Destinations) { self.root = .init(root: root) }

    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, macCatalyst 99, *)
    @Route func future(id: Int) -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
private final class AvailabilitySeedSplit: SplitCoordinatable {
    var columns: SplitColumns<AvailabilitySeedSplit>
    init(detail: Destinations) { columns = .init(sidebar: .home, detail: detail) }

    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, macCatalyst 99, *)
    @Route func future(id: Int) -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
private final class AvailabilitySeedRootFlow: FlowCoordinatable {
    var stack: FlowStack<AvailabilitySeedRootFlow>
    init(root: Destinations) { stack = .init(root: root, pushing: [.home]) }

    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, macCatalyst 99, *)
    @Route func future(id: Int) -> some View { EmptyView() }
}

@MainActor @Suite("Seeded structural route availability")
struct StructuralAvailabilityTests {
    @Test func unavailableInitialTabsAreLeftOut() {
        let tabs = AvailabilitySeedTabs(tabs: [.future(id: 1), .home, .future(id: 2), .detail(id: 3)]).activated()
        #expect(tabs.tabItems.tabs.count == 2)
        #expect(tabs.selectedTabDestination == .home)
        #expect(!tabs.isInTabItems(.future))
    }

    @Test func initialSelectionCountsAvailableTabsOnly() {
        let tabs = AvailabilitySeedTabs(tabs: [.future(id: 1), .home, .detail(id: 3)], selectedIndex: 1).activated()
        #expect(tabs.selectedTabDestination == .detail)
    }

    @Test func coldSelectionIgnoresUnavailableTabs() {
        let tabs = AvailabilitySeedTabs(tabs: [.future(id: 1), .home, .detail(id: 3)])
        tabs.selectFirstTab(.future).select(index: 1)
        #expect(tabs.activated().selectedTabDestination == .detail)
    }

    @Test func setTabsLeavesUnavailableCasesOut() {
        let tabs = AvailabilitySeedTabs(tabs: [.home]).activated()
        tabs.setTabs([.future(id: 1), .detail(id: 2)])
        #expect(tabs.tabItems.tabs.count == 1)
        #expect(tabs.selectedTabDestination == .detail)

        let kept = tabs.tabItems.tabs.map(\.id)
        tabs.setTabs([.future(id: 3)])
        #expect(tabs.tabItems.tabs.map(\.id) == kept)

        tabs.setTabs([])
        #expect(tabs.tabItems.tabs.isEmpty)
    }

    @Test func unavailableInitialRootStaysEmptyAndRecovers() {
        let root = AvailabilitySeedRoot(root: .future(id: 1)).activated()
        #expect(root.root.root == nil)
        #expect(!root.isRoot(.future))
        root.setRoot(.home)
        #expect(root.isRoot(.home))
    }

    @Test func unavailableInitialColumnStaysEmptyAndRecovers() {
        let split = AvailabilitySeedSplit(detail: .future(id: 1)).activated()
        #expect(split.sidebarDestination == .home)
        #expect(split.detailDestination == nil)
        split.setDetail(.home)
        #expect(split.detailDestination == .home)
    }

    @Test func unavailableFlowRootKeepsItsSeededPathAndRecovers() {
        let flow = AvailabilitySeedRootFlow(root: .future(id: 1)).activated()
        #expect(flow.stack.root == nil)
        #expect(flow.depth == 1)
        #expect(flow.topDestination == .home)
        flow.setRoot(.home)
        #expect(flow.stack.root != nil)
        #expect(flow.depth == 0)
    }
}
