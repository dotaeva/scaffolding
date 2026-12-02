import SwiftUI
import Scaffolding

// MARK: - Factory

extension AuthenticatedCoordinator {
    func makeHome() -> (HomeCoordinator, some View) {
        (HomeCoordinator(store: store),
         Label("Home", systemImage: "house"))
    }

    func makeTodos() -> (TodosCoordinator, some View) {
        (TodosCoordinator(store: store, toasts: toasts),
         Label("Todos", systemImage: "checklist"))
    }

    func makeProfile() -> (ProfileCoordinator, some View) {
        (ProfileCoordinator(user: user, store: store),
         Label("Profile", systemImage: "person.crop.circle"))
    }

    func makeTestbed() -> (TestbedCoordinator, some View) {
        (TestbedCoordinator(toasts: toasts),
         Label("Testbed", systemImage: "bed.double"))
    }
}
