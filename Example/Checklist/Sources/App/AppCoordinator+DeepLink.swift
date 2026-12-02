import Foundation
import Scaffolding

// MARK: - Deep links
// checklist://today · checklist://list/work · checklist://todo/6

extension AppCoordinator {
    func handle(_ url: URL) {
        // isRoot compares by Meta — never deep-link past onboarding.
        guard isRoot(.main) else { return }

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

    /// `setRoot` re-runs the route function, so the main tree is rebuilt —
    /// the cold-launch pattern. `.main` builds either shell, so it is not a
    /// typed route; the fresh shell is read back from the hierarchy snapshot.
    private func rebuildMain<Shell: Coordinatable>(as type: Shell.Type) -> Shell? {
        setRoot(.main)
        return shell(type)
    }

    /// Typed routes: each hop returns its child, so the walk is one chain.
    private func openToday() {
        switch layout {
        case .tabs:
            rebuildMain(as: MainTabCoordinator.self)?.selectFirstTab(.today)?.popToRoot()
        case .split:
            rebuildMain(as: MainSplitCoordinator.self)?.select(smartList: .today)
        }
    }

    private func open(_ list: TodoList) {
        switch layout {
        case .tabs:
            rebuildMain(as: MainTabCoordinator.self)?.openList(list)
        case .split:
            rebuildMain(as: MainSplitCoordinator.self)?.select(list: list)
        }
    }

    /// The same walk with the child held in a local — easy to branch
    /// mid-chain.
    private func open(_ todo: Todo) {
        switch layout {
        case .tabs:
            let tabs = rebuildMain(as: MainTabCoordinator.self)
            tabs?.openTodo(todo)
        case .split:
            let split = rebuildMain(as: MainSplitCoordinator.self)
            if let list = store.list(id: todo.listID) {
                split?.select(list: list)
            }
            split?.select(todo: todo)
        }
    }
}
