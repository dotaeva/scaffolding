import SwiftUI
import Scaffolding

/// The Search tab. Its tab route returns the three-element tuple, so the
/// system renders it with `TabRole.search`.
@MainActor
@Observable
@Scaffoldable(codable: true)
final class SearchCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<SearchCoordinator>(root: .search)

    let store: TodoStore

    init(store: TodoStore) {
        self.store = store
    }

    // MARK: Routes
    // The route table: one line per destination, with the bodies in
    // SearchCoordinator+Factory.swift. These declarations have to stay in the class
    // body — @Scaffoldable scans only the class declaration, so a route
    // moved to an extension generates no case.

    @Route func search() -> some View { makeSearch() }

    @Route func todo(todo: Todo) -> TodoDetailCoordinator { makeTodo(todo: todo) }
}

// MARK: - Navigation

extension SearchCoordinator {
    func open(_ todo: Todo) {
        route(to: .todo(todo: todo), policy: .distinct)
    }
}

// MARK: - Chrome

extension SearchCoordinator {
    func customize(_ view: AnyView) -> some View {
        view.scrollDismissesKeyboard(.immediately)
    }
}
