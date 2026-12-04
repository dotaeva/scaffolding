import SwiftUI
import Testing
import ScaffoldingTesting
@testable import Scaffolding

@MainActor @Observable @Scaffoldable(codable: true)
final class AvailabilityFlow: FlowCoordinatable {
    var stack = FlowStack<AvailabilityFlow>(root: .home)
    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, *)
    @Route func future(id: Int) -> FixtureFlow { .init() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class AvailabilityRoot: RootCoordinatable {
    var root = Root<AvailabilityRoot>(root: .home)
    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, *)
    @Route func future(id: Int) -> FixtureFlow { .init() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class AvailabilityTabs: TabCoordinatable {
    var tabItems = TabItems<AvailabilityTabs>(tabs: [.home])
    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, *)
    @Route func future(id: Int) -> FixtureFlow { .init() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class AvailabilitySplit: SplitCoordinatable {
    var columns = SplitColumns<AvailabilitySplit>(sidebar: .home, detail: .home)
    @Route func home() -> some View { EmptyView() }
    @available(macOS 99, iOS 99, tvOS 99, watchOS 99, *)
    @Route func future(id: Int) -> FixtureFlow { .init() }
}

@MainActor @Observable @Scaffoldable
final class IdentityFirst: FlowCoordinatable {
    let id = 42
    var stack = FlowStack<IdentityFirst>(root: .home)
    @Route func home() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
final class IdentitySecond: FlowCoordinatable {
    let id = 42
    var stack = FlowStack<IdentitySecond>(root: .home)
    @Route func home() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
final class IdentityHost: FlowCoordinatable {
    var stack = FlowStack<IdentityHost>(root: .home)
    @Route func home() -> some View { EmptyView() }
    @Route func first(_ value: IdentityFirst) -> IdentityFirst { value }
    @Route func second(_ value: IdentitySecond) -> IdentitySecond { value }
}

@MainActor @Observable @Scaffoldable
final class UnpersistedFlow: FlowCoordinatable {
    var stack = FlowStack<UnpersistedFlow>(root: .home, pushing: [.detail(id: 1)])
    @Route func home() -> some View { EmptyView() }
    @Route func detail(id: Int) -> some View { Text("\(id)") }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class RestorationFlow: FlowCoordinatable {
    var stack = FlowStack<RestorationFlow>(root: .child)
    @Route func child() -> UnpersistedFlow { .init() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class RestorationRoot: RootCoordinatable {
    var root = Root<RestorationRoot>(root: .child)
    @Route func child() -> UnpersistedFlow { .init() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class RestorationTabs: TabCoordinatable {
    var tabItems = TabItems<RestorationTabs>(tabs: [.other, .child], selectedIndex: 1)
    @Route func child() -> UnpersistedFlow { .init() }
    @Route func other() -> FixtureFlow { .init() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class RestorationSplit: SplitCoordinatable {
    var columns = SplitColumns<RestorationSplit>(sidebar: .other, content: .child, detail: .child)
    @Route func child() -> UnpersistedFlow { .init() }
    @Route func other() -> some View { EmptyView() }
}

@MainActor @Suite("Navigation invariants", .serialized, .timeLimit(.minutes(1)))
struct NavigationInvariantTests {
    private func unavailable<C: Coordinatable>(_ owner: C) throws -> C.Destinations where C.Destinations: Decodable {
        try JSONDecoder().decode(C.Destinations.self, from: Data(#"{"future":{"id":42}}"#.utf8))
    }

    @Test(arguments: [RoutePolicy.always, .distinct], [false, true])
    func allPresentationOverloadsSkipUnavailableRoutes(policy: RoutePolicy, cover: Bool) async throws {
        func check<C: Coordinatable>(_ owner: C) async throws where C.Destinations: Decodable {
            let route = try unavailable(owner)
            #expect(!route.isAvailable)
            let style: ModalPresentationType = cover ? .fullScreenCover : .sheet
            owner.present(route, as: style, policy: policy)
            #expect(!owner.isPresentingModal)
            #expect(owner._present(route, as: style, policy: policy, expecting: FixtureFlow.self) == nil)
            let combined = owner._present(route, as: style, policy: policy, expecting: FixtureFlow.self, awaiting: Int.self)
            #expect(combined.coordinator == nil)
            #expect(await combined.result() == nil)
            #expect(await owner.present(route, as: style, policy: policy, awaiting: Int.self) == nil)
            #expect(owner.pendingModalCount == 0)
        }
        try await check(AvailabilityFlow())
        try await check(AvailabilityRoot())
        try await check(AvailabilityTabs())
        try await check(AvailabilitySplit())
    }

    @Test func unavailableNavigationPreservesExistingBranches() async throws {
        let flow = AvailabilityFlow().activated()
        let route = try unavailable(flow)
        let rootID = flow.stack.root?.id
        flow.route(to: route)
        #expect(flow._route(to: route, expecting: FixtureFlow.self) == nil)
        #expect(await flow.route(to: route, awaiting: Int.self) == nil)
        let combined = flow._route(to: route, expecting: FixtureFlow.self, awaiting: Int.self)
        #expect(combined.coordinator == nil)
        #expect(await combined.result() == nil)
        _ = await flow.route(to: route, awaiting: Void.self)
        flow.setRoot(route)
        #expect(flow._setRoot(route, expecting: FixtureFlow.self) == nil)
        #expect(flow.stack.root?.id == rootID)
        #expect(flow.depth == 0)

        let root = AvailabilityRoot().activated()
        let rootRoute = try unavailable(root)
        let originalRoot = root.root.root?.id
        root.setRoot(rootRoute)
        #expect(root._setRoot(rootRoute, expecting: FixtureFlow.self) == nil)
        #expect(root.root.root?.id == originalRoot)

        let tabs = AvailabilityTabs().activated()
        let tabRoute = try unavailable(tabs)
        let originalTabs = tabs.tabItems.tabs.map(\.id)
        tabs.appendTab(tabRoute).insertTab(tabRoute, at: 0).setTabs([tabRoute])
        #expect(tabs._appendTab(tabRoute, expecting: FixtureFlow.self) == nil)
        #expect(tabs._insertTab(tabRoute, at: 0, expecting: FixtureFlow.self) == nil)
        #expect(tabs.tabItems.tabs.map(\.id) == originalTabs)

        let split = AvailabilitySplit().activated()
        let columnRoute = try unavailable(split)
        let originalDetail = split.columns.detail?.id
        split.setDetail(columnRoute).setSidebar(columnRoute).setContent(columnRoute)
        #expect(split._setDetail(columnRoute, expecting: FixtureFlow.self) == nil)
        #expect(split.columns.detail?.id == originalDetail)
        #expect(!split.columns.hasContentColumn)
    }

    @Test func equalPublicIDsDoNotShareOwnershipOrResults() async throws {
        let host = IdentityHost()
        let first = IdentityFirst()
        let second = IdentitySecond()
        let a = host._present(.first(first), expecting: IdentityFirst.self, awaiting: Int.self)
        let b = host._present(.second(second), as: .fullScreenCover, expecting: IdentitySecond.self, awaiting: Int.self)
        #expect(first.routeType == .sheet)
        #expect(second.routeType == .fullScreenCover)
        second.dismissCoordinator(returning: 7)
        #expect(await b.result() == 7)
        #expect(second.parent == nil)
        #expect(first.parent === host)
        host.dismissAllModals()
        #expect(await a.result() == nil)
    }

    @Test(arguments: ["flow", "root", "tabs", "split"], [NavigationRestorationMode.replace, .replay])
    func missingChildSnapshotsRespectRestorationMode(kind: String, mode: NavigationRestorationMode) async throws {
        let host: any Coordinatable = switch kind {
        case "flow": RestorationFlow()
        case "root": RestorationRoot()
        case "tabs": RestorationTabs()
        default: RestorationSplit()
        }
        host.activated()
        let snapshot = try host.captureNavigationStateWithReport()
        #expect(snapshot.report.issues.contains { $0.reason == .unsupportedCoordinator })
        let original = host.descendants(ofType: UnpersistedFlow.self)
        #expect(!original.isEmpty)
        let unaffectedTab = (host as? RestorationTabs)?.tabItems.tabs.first?.id
        var results: [@MainActor () async -> Int?] = []
        for child in original {
            #expect(child.depth == 1)
            child.route(to: .detail(id: 2))
            results.append(child._present(.detail(id: 3), expecting: FixtureFlow.self, awaiting: Int.self).result)
        }
        try host.restoreNavigationState(from: snapshot.data, mode: mode)
        host.activated()
        let restored = host.descendants(ofType: UnpersistedFlow.self)
        #expect(restored.count == original.count)
        for (old, current) in zip(original, restored) {
            if mode == .replace {
                #expect(current !== old)
                #expect(current.depth == 1)
                #expect(!current.isPresentingModal)
                #expect(old.parent == nil)
                #expect(old.depth == 0)
            } else {
                #expect(current === old)
                #expect(current.depth == 2)
                #expect(current.isPresentingModal)
                current.dismissAllModals()
            }
        }
        for result in results { #expect(await result() == nil) }
        if let tabs = host as? RestorationTabs {
            #expect(tabs.tabItems.tabs.first?.id == unaffectedTab)
            #expect(tabs.selectedTabIndex == 1)
        }
    }
}
