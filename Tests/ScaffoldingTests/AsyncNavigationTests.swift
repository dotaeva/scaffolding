//
//  AsyncNavigationTests.swift
//  ScaffoldingTests
//
//  Tests for route/present with awaiting: Void.self and the awaiting: result channel.
//

import Testing
import SwiftUI
@testable import Scaffolding

@MainActor
@Suite("Awaitable navigation")
struct AsyncNavigationTests {

    @Test("route(awaiting:) resumes when the destination is popped")
    func awaitedRouteResumesOnPop() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack

        let waiter = Task { _ = await flow.route(to: .settings, awaiting: Void.self) }
        while flow.anyStack.destinations.isEmpty { await Task.yield() }

        flow.pop()
        await waiter.value

        #expect(flow.anyStack.destinations.isEmpty)
    }

    @Test("route(awaiting:) resumes when the stack pops to root")
    func awaitedRouteResumesOnPopToRoot() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack
        flow.route(to: .settings)

        let waiter = Task { _ = await flow.route(to: .settings, awaiting: Void.self) }
        while flow.anyStack.destinations.count < 2 { await Task.yield() }

        flow.popToRoot()
        await waiter.value

        #expect(flow.anyStack.destinations.isEmpty)
    }

    @Test("route(awaiting:) with .distinct returns immediately when already on top")
    func awaitedRouteDistinctSkips() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack
        flow.route(to: .settings)

        _ = await flow.route(to: .settings, policy: .distinct, awaiting: Void.self)
        #expect(flow.anyStack.destinations.count == 1)
    }

    @Test("present(awaiting:) resumes when the modal is dismissed")
    func awaitedPresentResumesOnDismiss() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack

        let waiter = Task { _ = await flow.present(.sheetFlow, awaiting: Void.self) }
        while flow.anyStack.destinations.isEmpty { await Task.yield() }

        flow.dismissModal()
        await waiter.value

        #expect(flow.anyStack.destinations.isEmpty)
    }

    @Test("present(awaiting:) delivers the value from dismissCoordinator(returning:)")
    func awaitingResultDelivery() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack

        let waiter = Task { await flow.present(.sheetFlow, awaiting: String.self) }
        while flow.anyStack.destinations.isEmpty { await Task.yield() }

        let leaf = flow.anyStack.destinations.first?.coordinatable as? LeafFlowCoordinator
        leaf?.dismissCoordinator(returning: "token-123")

        let result = await waiter.value
        #expect(result == "token-123")
        #expect(flow.anyStack.destinations.isEmpty)
    }

    @Test("present(awaiting:) resumes with nil on a plain dismissal")
    func awaitingNilOnPlainDismiss() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack

        let waiter = Task { await flow.present(.sheetFlow, awaiting: String.self) }
        while flow.anyStack.destinations.isEmpty { await Task.yield() }

        flow.dismissModal()
        let result = await waiter.value
        #expect(result == nil)
    }

    @Test("present(awaiting:) resumes with nil on a result-type mismatch")
    func awaitingNilOnTypeMismatch() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack

        let waiter = Task { await flow.present(.sheetFlow, awaiting: Int.self) }
        while flow.anyStack.destinations.isEmpty { await Task.yield() }

        let leaf = flow.anyStack.destinations.first?.coordinatable as? LeafFlowCoordinator
        leaf?.dismissCoordinator(returning: "not an int")

        let result = await waiter.value
        #expect(result == nil)
    }

    @Test("present(awaiting:) on a RootCoordinatable resumes via dismissModal")
    func rootAwaitedPresent() async {
        let app = AppRootCoordinator()
        _ = app.anyRoot

        let waiter = Task { _ = await app.present(.login, awaiting: Void.self) }
        while app.anyRoot.modals.isEmpty { await Task.yield() }

        app.dismissModal()
        await waiter.value
        #expect(app.anyRoot.modals.isEmpty)
    }

    @Test("present(awaiting:) on a TabCoordinatable delivers a result")
    func tabAwaitingResult() async {
        let tabs = MainTabCoordinator()
        _ = tabs.anyTabItems

        let waiter = Task { await tabs.present(.settings, awaiting: Int.self) }
        while tabs.anyTabItems.modals.isEmpty { await Task.yield() }

        let settings = tabs.anyTabItems.modals.first?.coordinatable as? SettingsFlowCoordinator
        settings?.dismissCoordinator(returning: 7)

        let result = await waiter.value
        #expect(result == 7)
        #expect(tabs.anyTabItems.modals.isEmpty)
    }

    @Test("two awaiting observers both resume exactly once")
    func resolutionFiresOnce() async {
        let flow = HomeFlowCoordinator()
        _ = flow.anyStack
        var dismissCount = 0

        flow.present(.sheetFlow, whenDismissed: { dismissCount += 1 })
        let destination = flow.anyStack.destinations.first

        flow.dismissModal()
        destination?.resolveDismissal() // second resolution must be a no-op

        await settle()
        #expect(dismissCount == 1)
    }
}
