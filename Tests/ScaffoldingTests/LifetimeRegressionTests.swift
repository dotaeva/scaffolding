import SwiftUI
import Observation
import Testing
import ScaffoldingTesting
@testable import Scaffolding

@MainActor @Observable @Scaffoldable(codable: true)
final class FixtureFlow: FlowCoordinatable {
    var stack = FlowStack<FixtureFlow>(root: .screen(id: 1))
    @Route func screen(id: Int) -> some View { Text("\(id)") }
    @Route func child() -> any Coordinatable { FixtureFlow() }
    @Route func wrapper() -> any Coordinatable { FixtureRoot() }
    @Route func tabs() -> any Coordinatable { FixtureTabs() }
    @Route func split() -> any Coordinatable { FixtureSplit() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class FixtureRoot: RootCoordinatable {
    var root = Root<FixtureRoot>(root: .child(id: 1))
    @Route func child(id: Int) -> any Coordinatable { FixtureFlow() }
    @Route func other() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class FixtureTabs: TabCoordinatable {
    var tabItems = TabItems<FixtureTabs>(tabs: [.child(id: 1), .other])
    @Route func child(id: Int) -> any Coordinatable { FixtureFlow() }
    @Route func other() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class FixtureSplit: SplitCoordinatable {
    var columns = SplitColumns<FixtureSplit>(sidebar: .screen(id: 0), content: .screen(id: 1), detail: .child(id: 1))
    @Route func child(id: Int) -> any Coordinatable { FixtureFlow() }
    @Route func screen(id: Int) -> some View { Text("\(id)") }
}

@MainActor @Observable @Scaffoldable
final class FixtureFactoryTabs: TabCoordinatable {
    var tabItems = TabItems<FixtureFactoryTabs>(tabs: [.child])
    var calls = 0
    @Route func child() -> (any Coordinatable, some View, TabRole) {
        calls += 1
        return (FixtureFlow(), Text("\(calls)"), .search)
    }
}

@MainActor @Suite("Lifetime and ownership regressions", .serialized)
struct LifetimeRegressionTests {
    enum Removal: CaseIterable {
        case pop, popCount, popToRoot, setRoot, dismiss, back, dismissModal, dismissAll
    }

    @Test(arguments: Removal.allCases)
    func everyRemovalResolvesTheBranch(_ removal: Removal) async throws {
        let parent = FixtureFlow()
        var callbacks: [String] = []
        let child: FixtureFlow
        let resolved: FixtureFlow?
        if removal == .dismissModal || removal == .dismissAll {
            parent.present(.child, whenDismissed: { callbacks.append("owner") })
        } else {
            parent.route(to: .child, whenDismissed: { callbacks.append("owner") })
        }
        resolved = parent.stack.destinations.last?.coordinatable as? FixtureFlow
        child = try #require(resolved)
        child.route(to: .screen(id: 2), whenDismissed: { callbacks.append("push") })
        child.present(.screen(id: 3), whenDismissed: { callbacks.append("modal") })
        switch removal {
        case .pop: parent.pop()
        case .popCount: parent.pop(1)
        case .popToRoot: parent.popToRoot()
        case .setRoot: parent.setRoot(.screen(id: 9))
        case .dismiss: child.dismissCoordinator()
        case .back: parent.bindingStack(for: .push).wrappedValue = []
        case .dismissModal: parent.dismissModal()
        case .dismissAll: parent.dismissAllModals()
        }
        await settle()
        // Awaiting callers resume on later main-actor turns, in no fixed
        // order; each one resumes exactly once.
        #expect(callbacks.sorted() == ["modal", "owner", "push"])
        #expect(child.parent == nil)
        #expect(child.depth == 0)
        #expect(!child.isPresentingModal)
    }

    @Test func removalResolvesDeepestAndTopmostFirst() throws {
        let parent = FixtureFlow()
        parent.route(to: .child)
        let owner = try #require(parent.stack.destinations.last)
        let child = try #require(owner.coordinatable as? FixtureFlow)
        child.route(to: .screen(id: 2))
        child.present(.screen(id: 3))
        let push = try #require(child.stack.destinations.first)
        let modal = try #require(child.stack.destinations.last)

        // Awaiting callers resume on later turns in no fixed order, so the
        // order is read where it is decided.
        let order = detachForResolution([owner])

        #expect(order.count == 4)   // modal, push, the child's root, owner
        #expect(order.first === modal.resolution)
        #expect(order[1] === push.resolution)
        #expect(order.last === owner.resolution)
        #expect(child.parent == nil)
        #expect(child.depth == 0)
    }

    @Test(arguments: ["wrapper", "tabs", "split"])
    func removalTraversesStructuralChildrenAndContainerModals(_ kind: String) async throws {
        let route: FixtureFlow.Destinations = switch kind {
        case "wrapper": .wrapper
        case "tabs": .tabs
        default: .split
        }
        let parent = FixtureFlow()
        parent.route(to: route).activated()
        let branches = parent.descendants(ofType: FixtureFlow.self)
        #expect(!branches.isEmpty)
        var callbacks = 0
        for branch in branches {
            branch.route(to: .screen(id: 2), whenDismissed: { callbacks += 1 })
        }
        let container = try #require(parent.anyStack.destinations.last?.coordinatable)
        if let root = container as? FixtureRoot {
            root.present(.other, whenDismissed: { callbacks += 1 })
        } else if let tabs = container as? FixtureTabs {
            tabs.present(.other, whenDismissed: { callbacks += 1 })
        } else if let split = container as? FixtureSplit {
            split.present(.screen(id: 3), whenDismissed: { callbacks += 1 })
        }
        parent.pop()
        await settle()
        #expect(callbacks == branches.count + 1)
        #expect(branches.allSatisfy { $0.depth == 0 })
    }

    @Test func rootReplacementCallbackCanReplaceAgain() async throws {
        let root = FixtureRoot()
        let child = try #require(root.anyRoot.root?.coordinatable as? FixtureFlow)
        child.route(to: .screen(id: 2), whenDismissed: { root.setRoot(.child(id: 99)) })
        root.setRoot(.other)
        await settle()
        if case .child(let id) = root.anyRoot.root?.source as? FixtureRoot.Destinations {
            #expect(id == 99)
        } else { Issue.record("The callback's replacement was overwritten") }
    }

    @Test func retainedDestinationOwnsItsChildButNotItsOwner() {
        weak var owner: FixtureFlow?
        var destination: Destination?
        do {
            let flow = FixtureFlow()
            owner = flow
            destination = FixtureFlow.Destinations.child.value(for: flow)
        }
        // The child is built with the destination, while the owner is alive,
        // so nothing can call into a released owner later.
        #expect(owner == nil)
        #expect(destination?.coordinatable is FixtureFlow)
    }

    @Test func snapshotOfColdCoordinatorDoesNotInitializeIt() {
        let root = FixtureRoot()
        #expect(root.hierarchySnapshot().isEmpty)
        _ = root.debugHierarchy()
        #expect(!root.root.isSetup)
    }

    @Test func removingDormantChildDoesNotInitializeIt() throws {
        let parent = FixtureFlow()
        let child = try #require(parent._route(to: .child, expecting: FixtureFlow.self))
        parent.pop()
        #expect(!child.stack.isSetup)
    }

    @Test func removedChildReleasesAndSnapshotDoesNotKeepOwnerAlive() throws {
        weak var owner: FixtureFlow?
        weak var removed: FixtureFlow?
        var snapshot: [HierarchyNode] = []
        do {
            let parent = FixtureFlow()
            owner = parent
            removed = parent._route(to: .child, expecting: FixtureFlow.self)
            #expect(removed != nil)
            snapshot = parent.hierarchySnapshot()
            parent.pop()
        }
        #expect(owner == nil)
        #expect(removed != nil) // A snapshot intentionally retains its child handle.
        snapshot.removeAll()
        #expect(removed == nil)
    }

    @Test func invalidTabRouteDoesNotRestoreIntoAnUnrelatedChild() throws {
        let tabs = FixtureTabs().activated()
        let child = try #require(tabs._selectFirstTab(.child, expecting: FixtureFlow.self))
        child.route(to: .screen(id: 42))
        let node = try JSONDecoder().decode(NavigationStateNode.self, from: tabs.captureNavigationState())
        node.tabRoutes?[0] = Data("{}".utf8)
        let restored = FixtureTabs().activated()
        try restored.restoreNavigationState(from: JSONEncoder().encode(node), mode: .replay)
        #expect(restored.descendant(ofType: FixtureFlow.self)?.depth == 0)
    }

    @Test func olderSplitSnapshotKeepsDefaultContent() throws {
        let source = FixtureSplit()
        let node = try JSONDecoder().decode(NavigationStateNode.self, from: source.captureNavigationState())
        node.hasContentColumn = nil
        node.contentRoute = nil
        node.contentChild = nil
        let restored = FixtureSplit()
        try restored.restoreNavigationState(from: JSONEncoder().encode(node), mode: .replay)
        #expect(restored.anySplitColumns.hasContentColumn)
    }

    @Test func replacementRestoreIsIdempotentAndPreservesCompactColumn() throws {
        let source = FixtureSplit()
        source.setPreferredCompactColumn(.detail)
        source.present(.screen(id: 2))
        let data = try source.captureNavigationState()
        let restored = FixtureSplit()
        try restored.restoreNavigationState(from: data, mode: .replace)
        try restored.restoreNavigationState(from: data, mode: .replace)
        #expect(restored.anySplitColumns.modals.count == 1)
        #expect(restored.anySplitColumns.preferredCompactColumn == .detail)
    }

    @Test func cancelledTaskDoesNotPresent() async {
        let parent = FixtureFlow()
        let task = Task { @MainActor in await parent.present(.child, awaiting: Int.self) }
        task.cancel()
        #expect(await task.value == nil)
        #expect(!parent.isPresentingModal)
    }

    @Test func structuralRootReturnsResultToTheActualPresenter() async throws {
        let parent = FixtureFlow()
        let task = Task { @MainActor in await parent.present(.wrapper, awaiting: Int.self) }
        await waitUntil { parent.isPresentingModal }
        let wrapper = try #require(parent.anyStack.destinations.last?.coordinatable as? FixtureRoot)
        let leaf = try #require(wrapper.anyRoot.root?.coordinatable as? FixtureFlow)
        leaf.dismissCoordinator(returning: 42)
        #expect(await task.value == 42)
        #expect(!parent.isPresentingModal)
    }

    @Test func tabRootCannotDismissItsStructuralOwner() throws {
        let tabs = FixtureTabs().activated()
        let flow = try #require(tabs._selectFirstTab(.child, expecting: FixtureFlow.self))
        flow.route(to: .screen(id: 2))
        flow.dismissCoordinator()
        #expect(flow.depth == 1)
        #expect(tabs.tabItems.tabs.count == 2)
    }

    @Test func presentationStyleSurvivesRootWrappersAndRootReplacement() throws {
        let presenter = FixtureFlow()
        let wrapper = try #require(presenter._present(.wrapper, expecting: FixtureRoot.self))
        #expect(!wrapper.root.isSetup)
        let original = try #require(wrapper.anyRoot.root?.coordinatable as? FixtureFlow)
        #expect(original.anyStack.root?.presentationType == .sheet)
        wrapper.setRoot(.child(id: 2))
        let replacement = try #require(wrapper.anyRoot.root?.coordinatable as? FixtureFlow)
        #expect(replacement.anyStack.root?.presentationType == .sheet)
    }

    @Test func inheritedStyleDoesNotInitializeStructuralContainers() {
        let root = FixtureRoot()
        let tabs = FixtureTabs()
        let split = FixtureSplit()
        root.inheritPresentation(.sheet)
        tabs.inheritPresentation(.sheet)
        split.inheritPresentation(.sheet)
        #expect(!root.root.isSetup)
        #expect(!tabs.tabItems.isSetup)
        #expect(!split.columns.isSetup)
        let child = tabs.anyTabItems.tabs.first?.coordinatable as? FixtureFlow
        #expect(child?.anyStack.root?.presentationType == .sheet)
    }

    @Test func activatedCoordinatorsRelease() {
        weak var weakFlow: FixtureFlow?
        weak var weakRoot: FixtureRoot?
        weak var weakTabs: FixtureTabs?
        weak var weakSplit: FixtureSplit?
        do { let c = FixtureFlow(); _ = c.view; weakFlow = c }
        do { let c = FixtureRoot(); _ = c.view; weakRoot = c }
        do { let c = FixtureTabs(); _ = c.view; weakTabs = c }
        do { let c = FixtureSplit(); _ = c.view; weakSplit = c }
        #expect(weakFlow == nil)
        #expect(weakRoot == nil)
        #expect(weakTabs == nil)
        #expect(weakSplit == nil)
    }

    @Test func programmaticPopResolvesChildWork() async throws {
        let parent = FixtureFlow()
        let child = try #require(parent._route(to: .child, expecting: FixtureFlow.self))
        var dismissed = 0
        child.route(to: .screen(id: 2), whenDismissed: { dismissed += 1 })
        parent.pop()
        await settle()
        #expect(dismissed == 1)
        #expect(child.depth == 0)
    }

    @Test func rootSwapResolvesChildWork() async throws {
        let parent = FixtureRoot()
        let child = try #require(parent.anyRoot.root?.coordinatable as? FixtureFlow)
        var dismissed = 0
        child.route(to: .screen(id: 2), whenDismissed: { dismissed += 1 })
        parent.setRoot(.other)
        await settle()
        #expect(dismissed == 1)
    }

    @Test func tabRemovalResolvesChildWork() async throws {
        let parent = FixtureTabs()
        let child = try #require(parent._selectFirstTab(.child, expecting: FixtureFlow.self))
        var dismissed = 0
        child.route(to: .screen(id: 2), whenDismissed: { dismissed += 1 })
        parent.removeFirstTab(.child)
        await settle()
        #expect(dismissed == 1)
    }

    @Test func columnReplacementResolvesChildWork() async throws {
        let parent = FixtureSplit()
        let child = try #require(parent.anySplitColumns.detail?.coordinatable as? FixtureFlow)
        var dismissed = 0
        child.route(to: .screen(id: 2), whenDismissed: { dismissed += 1 })
        parent.setDetail(.screen(id: 2))
        await settle()
        #expect(dismissed == 1)
    }

    @Test func dismissRootWrappedModalFromLeaf() throws {
        let parent = FixtureFlow()
        let wrapper = try #require(parent._present(.wrapper, expecting: FixtureRoot.self))
        let child = try #require(wrapper.anyRoot.root?.coordinatable as? FixtureFlow)
        child.dismissCoordinator()
        #expect(!parent.isPresentingModal)
    }

    @Test func popToLastFindsLastIncludingRootCase() {
        let flow = FixtureFlow()
        flow.route(to: .screen(id: 2))
        flow.route(to: .screen(id: 3))
        flow.route(to: .child)
        flow.popToLast(.screen)
        #expect(flow.depth == 2)
    }

    @Test func coldTabAppendSurvivesActivation() {
        let tabs = FixtureTabs()
        tabs.appendTab(.child(id: 2))
        _ = tabs.view
        #expect(tabs.anyTabItems.tabs.count == 3)
    }

    @Test func coldTabReplacementSurvivesActivation() {
        let tabs = FixtureTabs()
        tabs.setTabs([.other])
        _ = tabs.view
        #expect(tabs.anyTabItems.tabs.count == 1)
        #expect(tabs.anyTabItems.tabs.first?.meta as? FixtureTabs.Destinations.Meta == .other)
    }

    @Test func coldTabRemovalSurvivesActivation() {
        let tabs = FixtureTabs()
        tabs.removeFirstTab(.child)
        _ = tabs.view
        #expect(tabs.anyTabItems.tabs.count == 1)
    }

    @Test func setTabsSelectsAfterEmptyState() {
        let tabs = FixtureTabs()
        _ = tabs.view
        tabs.setTabs([])
        tabs.setTabs([.other])
        #expect(tabs.anyTabItems.selectedTab == tabs.anyTabItems.tabs.first?.id)
    }

    @Test func tabFactoryRunsOnce() {
        let tabs = FixtureFactoryTabs()
        _ = tabs.view
        _ = tabs.anyTabItems.tabs.first?.tabItem
        #expect(tabs.calls == 1)
    }

    @Test func restorationPreservesAssociatedValues() throws {
        let flow = FixtureFlow()
        flow.setRoot(.screen(id: 42))
        let restoredFlow = FixtureFlow()
        try restoredFlow.restoreNavigationState(from: flow.captureNavigationState(), mode: .replay)
        if case .screen(let id) = restoredFlow.anyStack.root?.source as? FixtureFlow.Destinations {
            #expect(id == 42)
        } else { Issue.record("Missing root route") }

        let root = FixtureRoot()
        root.setRoot(.child(id: 42))
        let restoredRoot = FixtureRoot()
        try restoredRoot.restoreNavigationState(from: root.captureNavigationState(), mode: .replay)
        if case .child(let id) = restoredRoot.anyRoot.root?.source as? FixtureRoot.Destinations {
            #expect(id == 42)
        } else { Issue.record("Missing root route") }

        let tabs = FixtureTabs()
        _ = tabs.view
        tabs.setTabs([.child(id: 42), .other])
        let restoredTabs = FixtureTabs()
        try restoredTabs.restoreNavigationState(from: tabs.captureNavigationState(), mode: .replay)
        if case .child(let id) = restoredTabs.anyTabItems.tabs.first?.source as? FixtureTabs.Destinations {
            #expect(id == 42)
        } else { Issue.record("Missing tab route") }

        let split = FixtureSplit()
        split.setDetail(.child(id: 42))
        let restoredSplit = FixtureSplit()
        try restoredSplit.restoreNavigationState(from: split.captureNavigationState(), mode: .replay)
        if case .child(let id) = restoredSplit.anySplitColumns.detail?.source as? FixtureSplit.Destinations {
            #expect(id == 42)
        } else { Issue.record("Missing column route") }
    }

    @Test func restorationRemovesContentColumn() throws {
        let split = FixtureSplit()
        split.removeContent()
        let restored = FixtureSplit()
        try restored.restoreNavigationState(from: split.captureNavigationState(), mode: .replay)
        #expect(!restored.anySplitColumns.hasContentColumn)
    }

    @Test func restorationDoesNotDuplicateSeededPath() throws {
        let flow = FixtureFlow()
        flow.stack = FlowStack(root: .screen(id: 1), pushing: [.screen(id: 2)])
        let restored = FixtureFlow()
        restored.stack = FlowStack(root: .screen(id: 1), pushing: [.screen(id: 2)])
        try restored.restoreNavigationState(from: flow.captureNavigationState(), mode: .replace)
        #expect(restored.depth == 1)
    }

    @Test func snapshotDoesNotMaterializeDescendants() throws {
        let parent = FixtureFlow()
        let child = try #require(parent._route(to: .child, expecting: FixtureFlow.self))
        #expect(child.stack.isSetup == false)
        _ = parent.hierarchySnapshot()
        #expect(child.stack.isSetup == false)
    }

    @Test func cancellationReleasesAwaiter() async throws {
        let flow = FixtureFlow()
        var completed = false
        let task = Task { @MainActor in
            _ = await flow.present(.child, awaiting: Void.self)
            completed = true
        }
        for _ in 0..<1000 { if flow.isPresentingModal { break }; await Task.yield() }
        #expect(flow.isPresentingModal)
        task.cancel()
        for _ in 0..<1000 { if completed { break }; await Task.yield() }
        #expect(completed)
        flow.dismissModal()
        await task.value
    }

    @Test func dismissalCallbackCanStartNextRoute() async throws {
        let parent = FixtureFlow()
        parent.present(.child, whenDismissed: {
            parent.route(to: .screen(id: 99))
        })
        let child = try #require(parent.stack.destinations.last?.coordinatable as? FixtureFlow)
        child.dismissCoordinator()
        await settle()
        #expect(parent.depth == 1)
    }

    @Test func coldNavigationRunsAfterSeededPath() {
        let flow = FixtureFlow()
        flow.stack = FlowStack(root: .screen(id: 1), pushing: [.screen(id: 2)])
        flow.route(to: .screen(id: 3))
        let ids = flow.anyStack.destinations.compactMap { destination -> Int? in
            if case .screen(let id) = destination.source as? FixtureFlow.Destinations { return id }
            return nil
        }
        #expect(ids == [2, 3])
    }

    @Test func sheetRootSeparatesRouteFromPresentation() throws {
        let parent = FixtureFlow()
        let child = try #require(parent._present(.child, expecting: FixtureFlow.self))
        #expect(child.routeType == .sheet)
        #expect(child.anyStack.root?.routeType == .root)
        #expect(child.anyStack.root?.presentationType == .sheet)
    }
}
