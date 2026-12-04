import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension SearchCoordinator {
    func makeSearch() -> some View {
        SearchView(viewModel: SearchViewModel(store: store))
    }

    func makeTodo(todo: Todo) -> TodoDetailCoordinator {
        TodoDetailCoordinator(todo: todo, store: store)
    }
}
