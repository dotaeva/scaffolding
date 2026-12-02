import SwiftUI
import Scaffolding

/// A one-screen sub-flow that returns a number.
@MainActor
@Observable
@Scaffoldable
final class PickerCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<PickerCoordinator>(root: .picker)

    // MARK: Routes

    @Route func picker() -> some View { makePicker() }
}

// MARK: - Factory

extension PickerCoordinator {
    func makePicker() -> some View { PickerScreen() }
}

// MARK: - Result

extension PickerCoordinator {
    func pick(_ value: Int) {
        dismissCoordinator(returning: value)
    }

    /// Resumes the awaiting presenter with `nil`.
    func cancel() {
        dismissCoordinator()
    }
}

// MARK: - Presented content

extension PickerCoordinator {
    func customize(_ view: AnyView) -> some View {
        view.presentationDetents([.medium])
    }
}
