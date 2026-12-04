import SwiftUI
import Testing
import ScaffoldingTesting
@testable import Scaffolding

@MainActor @Observable @Scaffoldable
final class ReattachFlow: FlowCoordinatable {
    var stack: FlowStack<ReattachFlow>
    init(root child: ReattachFlow? = nil) {
        stack = FlowStack(root: child.map { .child($0) } ?? .screen(0))
    }
    @Route func screen(_ id: Int) -> some View { Text("\(id)") }
    // One route per child type: a route names the coordinator it builds.
    @Route func child(_ value: ReattachFlow) -> ReattachFlow { value }
    @Route func wrapper(_ value: ReattachRoot) -> ReattachRoot { value }
    @Route func tabs(_ value: ReattachTabs) -> ReattachTabs { value }
}

@MainActor @Observable @Scaffoldable
final class ReattachRoot: RootCoordinatable {
    var root: Root<ReattachRoot>
    init(_ value: ReattachFlow) { root = Root(root: .child(value)) }
    init(_ value: HostedFlow) { root = Root(root: .hosted(value)) }
    @Route func child(_ value: ReattachFlow) -> ReattachFlow { value }
    @Route func hosted(_ value: HostedFlow) -> HostedFlow { value }
    @Route func empty() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
final class ReattachTabs: TabCoordinatable {
    var tabItems: TabItems<ReattachTabs>
    init(_ value: ReattachFlow) { tabItems = TabItems(tabs: [.child(value)]) }
    init(_ value: ReattachRoot) { tabItems = TabItems(tabs: [.wrapper(value)]) }
    @Route func child(_ value: ReattachFlow) -> (ReattachFlow, some View) { (value, Text("Tab")) }
    @Route func wrapper(_ value: ReattachRoot) -> (ReattachRoot, some View) { (value, Text("Tab")) }
    @Route func empty() -> some View { EmptyView() }
}

@MainActor @Suite("Navigation reattachment regressions", .serialized)
struct NavigationReattachmentTests {
    @Test func coldRootWrapperRoutesCorrectly() {
        let leaf = ReattachFlow()
        let wrapper = ReattachRoot(leaf)
        let outer = ReattachFlow()
        outer.route(to: .wrapper(wrapper))
        outer.activated()
        leaf.route(to: .screen(1))
        #expect(leaf.hasLayerNavigationCoordinatable)
        #expect(outer.bindingStack(for: .push).wrappedValue.count == 2)
    }

    @Test func directFlowTabRoutesCorrectly() {
        let leaf = ReattachFlow()
        let tabs = ReattachTabs(leaf)
        let outer = ReattachFlow()
        outer.route(to: .tabs(tabs))
        outer.activated()
        leaf.route(to: .screen(1))
        leaf.present(.screen(2))
        #expect(outer.bindingStack(for: .push).wrappedValue.count == 2)
        #expect(outer.modalDestinations(for: .sheet).count == 1)
    }

    @Test func dynamicallyAddedTabReleasesPayload() {
        let tabs = ReattachTabs(ReattachFlow()).activated()
        weak var weakChild: ReattachFlow?
        do {
            let child = ReattachFlow()
            weakChild = child
            tabs.appendTab(.child(child))
        }
        tabs.removeLastTab(.child)
        #expect(weakChild == nil)
    }

    @Test func pushedTabsTraverseRootWrapper() {
        let leaf = ReattachFlow()
        let wrapper = ReattachRoot(leaf)
        let tabs = ReattachTabs(wrapper)
        let outer = ReattachFlow()
        outer.route(to: .tabs(tabs))
        outer.activated()
        leaf.route(to: .screen(1))
        #expect(leaf.hasLayerNavigationCoordinatable)
        #expect(outer.bindingStack(for: .push).wrappedValue.count == 2)
        leaf.present(.screen(2))
        #expect(outer.modalDestinations(for: .sheet).count == 1)
    }

    @Test func preactivatedWrapperAdoptsNavigationLayer() {
        let leaf = ReattachFlow()
        let wrapper = ReattachRoot(leaf).activated()
        let outer = ReattachFlow()
        outer.route(to: .wrapper(wrapper))
        leaf.route(to: .screen(1))
        #expect(leaf.hasLayerNavigationCoordinatable)
        #expect(outer.bindingStack(for: .push).wrappedValue.count == 2)
    }

    @Test func reusedWrapperAdoptsIndependentNavigationLayer() {
        let leaf = ReattachFlow()
        let wrapper = ReattachRoot(leaf)
        let outer = ReattachFlow()
        outer.route(to: .wrapper(wrapper))
        outer.activated()
        outer.pop()
        outer.present(.wrapper(wrapper))
        #expect(!wrapper.hasLayerNavigationCoordinatable)
        #expect(!leaf.hasLayerNavigationCoordinatable)
    }

    @Test func dismissPresentedModalClosesTheVisibleSheet() throws {
        let flow = ReattachFlow()
        flow.present(.screen(1))
        flow.present(.screen(2))
        let visible = try #require(flow.modalDestinations(for: .sheet).first)
        flow.dismissPresentedModal()
        #expect(!flow.stack.destinations.contains { $0.id == visible.id })
    }

    @Test func tabMembershipBeforeActivation() {
        let tabs = ReattachTabs(ReattachFlow())
        #expect(tabs.isInTabItems(.child))
        _ = tabs.badge(for: .child)
        #expect(tabs.isInTabItems(.child))
    }

    @Test func tabsReleaseRemovedInitialRoutePayload() {
        weak var weakChild: ReattachFlow?
        let tabs: ReattachTabs
        do {
            let child = ReattachFlow()
            weakChild = child
            tabs = ReattachTabs(child).activated()
        }
        tabs.removeFirstTab(.child)
        #expect(weakChild == nil)
    }

    @Test func poppedChildStillCanUseDestinationAfterBeingReusedAsRoot() throws {
        let child = ReattachFlow()
        let outer = ReattachFlow()
        outer.present(.child(child))
        child.activated()
        outer.dismissModal()
        let top = ReattachRoot(child).activated()
        let destination = try #require(child.stack.root)
        #expect(!destination.resolution.didResolve)
        #expect(destination.presentationType == .root)
        _ = top
    }
}

