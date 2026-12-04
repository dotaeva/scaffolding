import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension TodayCoordinator {
    func makeToday() -> some View {
        TodayView(viewModel: TodayViewModel(store: store))
    }

    /// A typed child: the route is marked `@Route`, so
    /// `route(to: .todo(todo:))` returns this `TodoDetailCoordinator`.
    func makeTodo(todo: Todo) -> TodoDetailCoordinator {
        TodoDetailCoordinator(todo: todo, store: store)
    }

    /// Modal sub-flow that hands back the task it created.
    func makeNewTodo(source: TaskSource) -> NewTodoCoordinator {
        NewTodoCoordinator(source: source, store: store)
    }

    /// View-only modal presented as a cover (a sheet on macOS, which has
    /// no covers — the state still reports `.fullScreenCover`).
    func makeFocus() -> some View {
        FocusSessionView(todo: store.todos(in: .today).first)
    }
}
