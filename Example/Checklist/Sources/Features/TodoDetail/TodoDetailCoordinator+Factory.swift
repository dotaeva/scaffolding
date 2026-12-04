import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension TodoDetailCoordinator {
    func makeDetail(todo: Todo) -> some View {
        TodoDetailView(viewModel: TodoDetailViewModel(todo: todo, store: store))
    }

    /// A pushed editor for the long-form notes.
    func makeNotes(todo: Todo) -> some View {
        NotesEditorView(viewModel: TodoDetailViewModel(todo: todo, store: store))
    }

    /// Modal sub-flow returning the chosen tags.
    func makeTagPicker(selected: [String]) -> TagPickerCoordinator {
        TagPickerCoordinator(selected: selected, tags: store.tags)
    }
}
