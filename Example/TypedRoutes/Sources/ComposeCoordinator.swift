import SwiftUI
import Scaffolding

/// A modal child with a parameter, presented by the tab shell.
@MainActor @Observable @Scaffoldable
final class ComposeCoordinator: @MainActor FlowCoordinatable {
    let draft: String
    var stack = FlowStack<ComposeCoordinator>(root: .editor)

    init(draft: String) {
        self.draft = draft
    }

    @Route func editor() -> some View { ComposeScreen(draft: draft) }
    @Route func preview() -> some View { PreviewScreen(draft: draft) }
}

extension ComposeCoordinator {
    func showPreview() {
        route(to: .preview)
    }

    func close() {
        dismissCoordinator()
    }
}

private struct ComposeScreen: View {
    let draft: String
    @Environment(ComposeCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Compose") {
            Text(draft)
            Button("Preview") { coordinator.showPreview() }
            Button("Close") { coordinator.close() }
        }
    }
}

private struct PreviewScreen: View {
    let draft: String
    @Environment(ComposeCoordinator.self) private var coordinator

    var body: some View {
        Screen(title: "Preview") {
            Text(draft)
            Button("Close") { coordinator.close() }
        }
    }
}
