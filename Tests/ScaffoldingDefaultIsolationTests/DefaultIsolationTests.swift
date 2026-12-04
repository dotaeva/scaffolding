//
//  DefaultIsolationTests.swift
//  ScaffoldingDefaultIsolationTests
//
//  This target builds with `defaultIsolation(MainActor.self)`, the setting
//  new Xcode app targets use. Coordinators here carry no `@MainActor`.
//

import Testing
import SwiftUI
import Observation
import Scaffolding
import ScaffoldingTesting

@Observable @Scaffoldable(codable: true)
final class IsolatedSettingsFlow: FlowCoordinatable {
    var stack = FlowStack<IsolatedSettingsFlow>(root: .general)

    @Route func general() -> some View { EmptyView() }
    @Route func account() -> some View { EmptyView() }
}

@Observable @Scaffoldable(codable: true)
final class IsolatedHomeFlow: FlowCoordinatable {
    var stack = FlowStack<IsolatedHomeFlow>(root: .home)

    @Route func home() -> some View { EmptyView() }
    @Route func detail(id: Int, title: String = "Untitled") -> some View { Text(title) }
    @Route func settings() -> IsolatedSettingsFlow { .init() }
}

extension IsolatedHomeFlow {
    func openAccount() {
        route(to: .settings)?.route(to: .account)
    }
}

@Observable @Scaffoldable(codable: true)
final class IsolatedTabs: TabCoordinatable {
    var tabItems = TabItems<IsolatedTabs>(tabs: [.home, .settings])

    @Route func home() -> (IsolatedHomeFlow, some View) { (IsolatedHomeFlow(), Text("Home")) }
    @Route func settings() -> (IsolatedSettingsFlow, some View) { (IsolatedSettingsFlow(), Text("Settings")) }
}

@Observable @Scaffoldable(codable: true)
final class IsolatedSplit: SplitCoordinatable {
    var columns = SplitColumns<IsolatedSplit>(sidebar: .sidebar, detail: .detail(id: 1))

    @Route func sidebar() -> some View { EmptyView() }
    @Route func detail(id: Int) -> IsolatedHomeFlow { .init() }
}

@Observable @Scaffoldable(codable: true)
final class IsolatedApp: RootCoordinatable {
    var root = Root<IsolatedApp>(root: .tabs)

    @Route func tabs() -> IsolatedTabs { .init() }
    @Route func split() -> IsolatedSplit { .init() }
}

@Suite("Coordinators in a module with MainActor default isolation", .timeLimit(.minutes(1)))
struct DefaultIsolationTests {
    @Test func typedChainsReachTheChild() {
        let app = IsolatedApp().activated()
        let home = app.setRoot(.tabs)?.selectFirstTab(.home)
        home?.openAccount()
        #expect(home?.topDestination == .settings)
        #expect(app.descendant(ofType: IsolatedSettingsFlow.self)?.topDestination == .account)
    }

    @Test func defaultArgumentsAndMetaCasesCompare() {
        let home = IsolatedHomeFlow()
        home.route(to: .detail(id: 1))
        #expect(home.isInStack(.detail))
        #expect(IsolatedHomeFlow.Destinations.detail(id: 2).meta == .detail)
    }

    @Test func navigationStateRoundTrips() throws {
        let source = IsolatedApp().activated()
        source.setRoot(.split)?.setDetail(.detail(id: 7))?.route(to: .detail(id: 3, title: "Three"))
        let captured = try source.captureNavigationStateWithReport()
        #expect(captured.report.issues.isEmpty)

        let restored = IsolatedApp()
        let report = try restored.restoreNavigationStateWithReport(from: captured.data)
        #expect(report.issues.isEmpty)
        #expect(restored.isRoot(.split))
        #expect(restored.descendant(ofType: IsolatedHomeFlow.self)?.topDestination == .detail)
    }

    @Test func awaitedResultsReturn() async {
        let home = IsolatedHomeFlow()
        let (settings, result) = home.present(.settings, awaiting: Int.self)
        settings?.dismissCoordinator(returning: 4)
        #expect(await result() == 4)
    }
}
