import Foundation
import Scaffolding

// MARK: - Deep links
// checklist://today · checklist://list/work · checklist://todo/6

extension AppCoordinator {
    func handle(_ url: URL) {
        // Never deep-link past onboarding.
        guard isShowingShell else { return }

        switch url.host() {
        case "today":
            openToday()
        case "list":
            guard let list = store.list(id: url.lastPathComponent) else { return }
            open(list)
        case "todo":
            guard let id = Int(url.lastPathComponent), let todo = store.todo(id: id) else { return }
            open(todo)
        default:
            break
        }
    }

    /// `setRoot` re-runs the route function, so the shell is rebuilt — the
    /// cold-launch pattern. Each shell is a typed route: `setRoot` returns
    /// it, and every further hop returns its child, so the walk is one chain.
    private func openToday() {
        switch layout {
        case .tabs:
            setRoot(.tabs)?.selectFirstTab(.today)?.popToRoot()
        case .split:
            setRoot(.split)?.select(smartList: .today)
        }
    }

    private func open(_ list: TodoList) {
        switch layout {
        case .tabs:
            setRoot(.tabs)?.openList(list)
        case .split:
            setRoot(.split)?.select(list: list)
        }
    }

    /// The same walk with the child held in a local — easy to branch
    /// mid-chain.
    private func open(_ todo: Todo) {
        switch layout {
        case .tabs:
            let tabs = setRoot(.tabs)
            tabs?.openTodo(todo)
        case .split:
            let split = setRoot(.split)
            if let list = store.list(id: todo.listID) {
                split?.select(list: list)
            }
            split?.select(todo: todo)
        }
    }
}
