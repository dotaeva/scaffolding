import SwiftUI
import Observation
import Scaffolding

@MainActor @Observable @Scaffoldable
final class ResultFlow: FlowCoordinatable {
    var stack = FlowStack<ResultFlow>(root: .screen)
    @Route func screen() -> some View { ResultScreen() }
    @Route func child() -> ResultFlow { ResultFlow() }
}

@MainActor @Observable @Scaffoldable
final class ResultRoot: RootCoordinatable {
    var root = Root<ResultRoot>(root: .child)
    @Route func child() -> ResultFlow { ResultFlow() }
}

@MainActor @Observable @Scaffoldable
final class ResultTabs: TabCoordinatable {
    var tabItems = TabItems<ResultTabs>(tabs: [.child])
    @Route func child() -> ResultFlow { ResultFlow() }
}

@MainActor @Observable @Scaffoldable
final class ResultSplit: SplitCoordinatable {
    var columns = SplitColumns<ResultSplit>(sidebar: .child, detail: .child)
    @Route func child() -> ResultFlow { ResultFlow() }
}

struct ResultScreen: View {
    @Environment(\.destination) private var destination
    @Environment(\.dismiss) private var dismiss
    @Environment(ResultFlow.self) private var coordinator

    var body: some View {
        Button("Choose") { destination.dismiss(returning: "chosen") }
        Button("Pop") { coordinator.pop() }
        Button("Close destination") { destination.dismiss() }
        Button("Native dismiss") { dismiss() }
    }
}

@MainActor
func modernNavigation(
    flow: ResultFlow, root: ResultRoot, tabs: ResultTabs, split: ResultSplit
) async {
    // Existing synchronous calls must remain valid inside async code too.
    flow.route(to: .screen)
    flow.present(.child)
    _ = flow.route(to: .child)
    _ = flow.present(.child)
    _ = flow.setRoot(.child)
    _ = flow.popToFirst(.child)
    _ = flow.popToLast(.child)
    _ = await flow.route(to: .screen, awaiting: String.self)
    _ = await flow.present(.child, awaiting: Void.self)

    root.present(.child)
    _ = root.present(.child)
    _ = root.setRoot(.child)
    _ = await root.present(.child, awaiting: String.self)

    tabs.present(.child)
    _ = tabs.present(.child)
    _ = tabs.selectFirstTab(.child)
    _ = tabs.selectLastTab(.child)
    _ = tabs.select(index: 0, expecting: ResultFlow.self)
    _ = tabs.select(id: UUID(), expecting: ResultFlow.self)
    _ = tabs.appendTab(.child)
    _ = tabs.insertTab(.child, at: 0)
    _ = await tabs.present(.child, awaiting: String.self)

    split.present(.child)
    _ = split.present(.child)
    _ = split.setSidebar(.child)
    _ = split.setContent(.child)
    _ = split.setDetail(.child)
    _ = await split.present(.child, awaiting: String.self)
}

// Without `await`, awaiting: navigates synchronously and returns the child
// with a closure for its result, including outside async contexts.
@MainActor
func combinedNavigation(
    flow: ResultFlow, root: ResultRoot, tabs: ResultTabs, split: ResultSplit
) {
    let push = flow.route(to: .child, policy: .distinct, awaiting: String.self)
    let modal = flow.present(.child, as: .fullScreenCover, awaiting: Void.self)
    let rootModal = root.present(.child, awaiting: String.self)
    let tabModal = tabs.present(.child, awaiting: String.self)
    let splitModal = split.present(.child, awaiting: String.self)
    let pushed: ResultFlow? = push.coordinator
    pushed?.route(to: .screen)
    modal.coordinator?.route(to: .screen)
    Task { @MainActor in
        let _: String? = await push.result()
        let _: Void? = await modal.result()
        let _: String? = await rootModal.result()
        let _: String? = await tabModal.result()
        let _: String? = await splitModal.result()
    }
}
