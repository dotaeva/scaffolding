import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension NewTodoCoordinator {
    func makeCompose() -> some View { NewTodoView(viewModel: draft) }

    func makeListPicker() -> some View { ListPickerView(viewModel: draft) }
}
