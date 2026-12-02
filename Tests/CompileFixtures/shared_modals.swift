import SwiftUI
import Scaffolding

@MainActor func genericNavigation<C: Coordinatable>(_ coordinator: C, route: C.Destinations) async {
    coordinator.present(route)
    _ = coordinator.isPresentingModal
    coordinator.dismissPresentedModal()
    let result = Task { await coordinator.present(route, awaiting: String.self) }
    coordinator.dismissAllModals()
    _ = await result.value
    _ = await coordinator.present(route, policy: .distinct, awaiting: String.self)
}
