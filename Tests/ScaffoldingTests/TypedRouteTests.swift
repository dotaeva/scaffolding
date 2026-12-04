//
//  TypedRouteTests.swift
//  ScaffoldingTests
//
//  Typed routes: a route that returns a concrete coordinator makes
//  navigation return that coordinator's type, without `expecting:`.
//

import Testing
import SwiftUI
import Observation
import Scaffolding
import ScaffoldingTesting

@MainActor @Observable @Scaffoldable
final class TypedSettingsFlow: @MainActor FlowCoordinatable {
    var stack = FlowStack<TypedSettingsFlow>(root: .general)

    @Route func general() -> some View { EmptyView() }
    @Route func account() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable
final class TypedProfileFlow: @MainActor FlowCoordinatable {
    let userID: Int
    var stack = FlowStack<TypedProfileFlow>(root: .main)

    init(userID: Int) { self.userID = userID }

    @Route func main() -> some View { EmptyView() }
}

@MainActor @Observable @Scaffoldable(codable: true)
final class TypedHomeFlow: @MainActor FlowCoordinatable {
    var stack = FlowStack<TypedHomeFlow>(root: .home)

    @Route func home() -> some View { EmptyView() }
    @Route func detail(id: Int) -> some View { EmptyView() }

    @Route func settings() -> TypedSettingsFlow { .init() }

    @Route func profile(userID: Int) -> TypedProfileFlow { .init(userID: userID) }

    /// A second route to the same child type shares its overloads.
    @Route func preferences() -> TypedSettingsFlow { .init() }

    // A route inside #if keeps the untyped call.
    #if canImport(SwiftUI)
    @Route func conditional() -> TypedSettingsFlow { .init() }
    #endif

    // A concrete return without the attribute stays a plain helper.
    func makeSettings() -> TypedSettingsFlow { TypedSettingsFlow() }
}

extension TypedHomeFlow {
    func openAccount() {
        route(to: .settings)?.route(to: .account)
    }
}

@MainActor @Observable @Scaffoldable
final class TypedAppRoot: @MainActor RootCoordinatable {
    var root = Root<TypedAppRoot>(root: .splash)

    @Route func splash() -> some View { EmptyView() }

    @Route func main() -> TypedHomeFlow { .init() }

    @Route func tabs() -> TypedTabs { .init() }
}

@MainActor @Observable @Scaffoldable
final class TypedSplit: @MainActor SplitCoordinatable {
    var columns = SplitColumns<TypedSplit>(sidebar: .sidebar, detail: .placeholder)

    @Route func sidebar() -> some View { EmptyView() }
    @Route func placeholder() -> some View { EmptyView() }

    @Route func profile(userID: Int) -> TypedProfileFlow { .init(userID: userID) }
}

@MainActor @Observable @Scaffoldable
final class TypedTabs: @MainActor TabCoordinatable {
    var tabItems = TabItems<TypedTabs>(tabs: [.home, .profile(userID: 1)])

    @Route func home() -> (TypedHomeFlow, some View) { (TypedHomeFlow(), Text("Home")) }

    @Route func profile(userID: Int) -> (TypedProfileFlow, some View, TabRole) {
        (TypedProfileFlow(userID: userID), Text("Profile"), .search)
    }

    @Route func settings() -> (TypedSettingsFlow, TabRole) { (TypedSettingsFlow(), .search) }

    @Route func plain() -> (some View, some View) { (Text("Plain"), Text("Plain")) }

    @Route func compose() -> TypedSettingsFlow { .init() }
}

/// Whether the compiler inferred `Expected` for the value, with no annotation
/// steering the overload.
private func inferred<Value, Expected>(_: Value, is _: Expected.Type) -> Bool {
    Value.self == Expected.self
}

@MainActor
@Suite("Typed routes")
struct TypedRouteTests {
    @Test("A pushed typed route returns the concrete child")
    func pushReturnsConcreteChild() {
        let home = TypedHomeFlow().activated()
        let settings = home.route(to: .settings)

        #expect(inferred(settings, is: TypedSettingsFlow?.self))
        #expect(settings?.parent === home)
        #expect(settings?.routeType == .push)
        #expect(home.depth == 1)
        #expect(home.topDestination == .settings)
    }

    @Test("A typed route keeps its payload")
    func payloadReachesTheChild() {
        let home = TypedHomeFlow().activated()
        let profile = home.route(to: .profile(userID: 7))

        #expect(inferred(profile, is: TypedProfileFlow?.self))
        #expect(profile?.userID == 7)
    }

    @Test("A deep link chains through the child without expecting:")
    func chainsIntoTheChild() {
        let home = TypedHomeFlow().activated()
        home.openAccount()

        #expect(home.depth == 1)
        #expect(home.descendant(ofType: TypedSettingsFlow.self)?.topDestination == .account)
    }

    @Test("Two routes to one child type share the typed overload")
    func routesSharingAChildType() {
        let home = TypedHomeFlow().activated()
        let preferences = home.route(to: .preferences)

        #expect(inferred(preferences, is: TypedSettingsFlow?.self))
        #expect(home.topDestination == .preferences)
    }

    @Test("View routes, conditional routes, and stored enum values keep returning Self")
    func untypedCallsAreUnchanged() {
        let home = TypedHomeFlow().activated()

        #expect(inferred(home.route(to: .detail(id: 1)), is: TypedHomeFlow.self))
        #expect(inferred(home.route(to: .conditional), is: TypedHomeFlow.self))

        let stored: TypedHomeFlow.Destinations = .settings
        #expect(inferred(home.route(to: stored), is: TypedHomeFlow.self))
        #expect(home.depth == 3)

        // The result stays discardable.
        home.route(to: .settings)
        #expect(home.depth == 4)
    }

    @Test("A .distinct skip returns nil and pushes nothing")
    func distinctSkipReturnsNil() {
        let home = TypedHomeFlow().activated()
        home.route(to: .settings)

        #expect(home.route(to: .settings, policy: .distinct) == nil)
        #expect(home.depth == 1)
    }

    @Test("A presented typed route returns the concrete child")
    func presentReturnsConcreteChild() {
        let home = TypedHomeFlow().activated()
        let sheet = home.present(.settings)
        let cover = home.present(.profile(userID: 3), as: .fullScreenCover)

        #expect(inferred(sheet, is: TypedSettingsFlow?.self))
        #expect(sheet?.routeType == .sheet)
        #expect(inferred(cover, is: TypedProfileFlow?.self))
        #expect(cover?.routeType == .fullScreenCover)
        #expect(home.pendingModalCount == 1)

        // Every argument spelled out still picks the typed overload.
        let explicit = home.present(.settings, as: .sheet, policy: .always)
        #expect(inferred(explicit, is: TypedSettingsFlow?.self))
    }

    @Test("awaiting: bound to a tuple returns the child and a result closure")
    func combinedAwaitingReturnsTheChild() async {
        let home = TypedHomeFlow().activated()

        let (sheet, sheetResult) = home.present(.settings, awaiting: Int.self)
        #expect(inferred(sheet, is: TypedSettingsFlow?.self))
        sheet?.dismissCoordinator(returning: 5)
        #expect(await sheetResult() == 5)

        let (pushed, pushedResult) = home.route(to: .profile(userID: 2), awaiting: String.self)
        #expect(inferred(pushed, is: TypedProfileFlow?.self))
        #expect(pushed?.userID == 2)
        pushed?.dismissCoordinator(returning: "done")
        #expect(await pushedResult() == "done")

        // A .distinct skip yields no child and an immediately nil result.
        home.route(to: .settings)
        let (skipped, skippedResult) = home.route(to: .settings, policy: .distinct, awaiting: Int.self)
        #expect(skipped == nil)
        #expect(await skippedResult() == nil)
    }

    @Test("The suspending awaiting: form is unchanged for a typed route")
    func simpleAwaitingStillSuspends() async {
        let home = TypedHomeFlow().activated()
        let waiting = Task { await home.present(.settings, awaiting: Int.self) }
        guard await waitUntil({ home.isPresentingModal }, timeout: .seconds(2)) else {
            waiting.cancel()
            return
        }
        home.descendant(ofType: TypedSettingsFlow.self)?.dismissCoordinator(returning: 9)
        let value = await waiting.value
        #expect(inferred(value, is: Int?.self))
        #expect(value == 9)
    }

    @Test("Popping to a typed route returns its child")
    func popToReturnsConcreteChild() {
        let home = TypedHomeFlow().activated()
        let settings = home.route(to: .settings)
        home.route(to: .detail(id: 1)).route(to: .profile(userID: 3)).route(to: .detail(id: 2))

        let last = home.popToLast(.profile)
        #expect(inferred(last, is: TypedProfileFlow?.self))
        #expect(last?.userID == 3)

        let first = home.popToFirst(.settings)
        #expect(inferred(first, is: TypedSettingsFlow?.self))
        #expect(first === settings)
        #expect(home.depth == 1)

        #expect(home.popToFirst(.profile) == nil)
        #expect(inferred(home.popToFirst(.detail), is: TypedHomeFlow.self))
    }

    @Test("Selecting a typed tab returns its child")
    func tabSelectionReturnsConcreteChild() {
        let tabs = TypedTabs().activated()

        let profile = tabs.selectFirstTab(.profile)
        #expect(inferred(profile, is: TypedProfileFlow?.self))
        #expect(profile?.userID == 1)
        #expect(tabs.selectedTabIndex == 1)

        let home = tabs.selectLastTab(.home)
        #expect(inferred(home, is: TypedHomeFlow?.self))
        #expect(home?.parent === tabs)
        #expect(tabs.selectedTabIndex == 0)

        // A typed tab chains straight into the child's own typed routes.
        tabs.selectFirstTab(.home)?.route(to: .settings)?.route(to: .account)
        #expect(tabs.descendant(ofType: TypedSettingsFlow.self)?.topDestination == .account)

        // No tab holds this route, so there is nothing to return.
        #expect(tabs.selectFirstTab(.settings) == nil)
    }

    @Test("A cold deep link walks root, typed tab and child flow in one chain")
    func coldDeepLinkThroughTypedTab() {
        // Nothing is activated or rendered: every hop resolves on demand.
        let app = TypedAppRoot()
        let tabs = app.setRoot(.tabs)
        let home = tabs?.selectFirstTab(.home)
        let settings = home?.route(to: .settings)
        settings?.route(to: .account)

        #expect(tabs != nil)
        #expect(home != nil)
        #expect(settings?.topDestination == .account)
        // The child the chain drove is the one the tab holds, not a second instance.
        #expect(app.descendant(ofType: TypedHomeFlow.self) === home)
        #expect(home?.depth == 1)
    }

    @Test("Appending and inserting a typed tab returns its child")
    func tabMutationReturnsConcreteChild() {
        let tabs = TypedTabs().activated()

        let appended = tabs.appendTab(.profile(userID: 8))
        #expect(inferred(appended, is: TypedProfileFlow?.self))
        #expect(appended?.userID == 8)

        let inserted = tabs.insertTab(.settings, at: 0)
        #expect(inferred(inserted, is: TypedSettingsFlow?.self))
        #expect(inserted?.parent === tabs)

        #expect(inferred(tabs.appendTab(.plain), is: TypedTabs.self))
        #expect(inferred(tabs.selectFirstTab(.plain), is: TypedTabs.self))
        #expect(tabs.tabItems.tabs.count == 5)
    }

    @Test("A tab coordinator presents a typed route")
    func tabPresentReturnsConcreteChild() async {
        let tabs = TypedTabs().activated()
        let compose = tabs.present(.compose)
        #expect(inferred(compose, is: TypedSettingsFlow?.self))
        #expect(compose?.routeType == .sheet)

        let (child, result) = tabs.present(.compose, as: .fullScreenCover, awaiting: Bool.self)
        child?.dismissCoordinator(returning: true)
        #expect(await result() == true)
    }

    @Test("A root swap returns the concrete child")
    func setRootReturnsConcreteChild() {
        let app = TypedAppRoot().activated()
        let home = app.setRoot(.main)

        #expect(inferred(home, is: TypedHomeFlow?.self))
        #expect(app.isRoot(.main))
        #expect(home?.parent === app)

        app.setRoot(.main)?.route(to: .settings)?.route(to: .account)
        #expect(app.descendant(ofType: TypedSettingsFlow.self)?.topDestination == .account)
    }

    @Test("A flow's root swap returns the concrete child")
    func flowSetRootReturnsConcreteChild() {
        let home = TypedHomeFlow().activated()
        let settings = home.setRoot(.settings)

        #expect(inferred(settings, is: TypedSettingsFlow?.self))
        #expect(settings?.parent === home)

        let animated = home.setRoot(.profile(userID: 6), animation: .default)
        #expect(inferred(animated, is: TypedProfileFlow?.self))
        #expect(animated?.userID == 6)
    }

    @Test("A split column setter returns the concrete child")
    func columnSetterReturnsConcreteChild() {
        let split = TypedSplit().activated()
        let profile = split.setDetail(.profile(userID: 9))

        #expect(inferred(profile, is: TypedProfileFlow?.self))
        #expect(profile?.userID == 9)
        #expect(split.isDetail(.profile))
        #expect(split.setDetail(.profile(userID: 10), policy: .distinct) == nil)
    }

    @Test("Typed routes are ordinary cases for capture and restoration")
    func restorationIsUnchanged() throws {
        let home = TypedHomeFlow().activated()
        home.route(to: .profile(userID: 4))
        let data = try home.captureNavigationState()

        let restored = TypedHomeFlow().activated()
        try restored.restoreNavigationState(from: data, mode: .replace)

        #expect(restored.topDestination == .profile)
        #expect(restored.descendant(ofType: TypedProfileFlow.self)?.userID == 4)
    }
}
