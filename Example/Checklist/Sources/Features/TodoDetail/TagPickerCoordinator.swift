import SwiftUI
import Scaffolding

/// A one-screen sub-flow that returns the chosen tags.
@MainActor
@Observable
@Scaffoldable
final class TagPickerCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<TagPickerCoordinator>(root: .picker)

    let tags: [String]
    var selected: Set<String>

    init(selected: [String], tags: [String]) {
        self.tags = tags
        self.selected = Set(selected)
    }

    // MARK: Routes
    // The route table: one line per destination, with the bodies in
    // TagPickerCoordinator+Factory.swift. These declarations have to stay in the class
    // body — @Scaffoldable scans only the class declaration, so a route
    // moved to an extension generates no case.

    @Route func picker() -> some View { makePicker() }
}

// MARK: - Chrome

extension TagPickerCoordinator {
    func customize(_ view: AnyView) -> some View {
        view.sheetSizing(minHeight: 320, idealHeight: 380)
            .presentationDetents([.medium])
    }
}

// MARK: - Result

extension TagPickerCoordinator {
    func toggle(_ tag: String) {
        if selected.contains(tag) {
            selected.remove(tag)
        } else {
            selected.insert(tag)
        }
    }

    /// Hands the result to the awaiting presenter, then dismisses.
    func confirm() {
        dismissCoordinator(returning: tags.filter(selected.contains))
    }

    /// A plain dismissal resumes the presenter with `nil`, so cancellation
    /// needs no separate channel.
    func cancel() {
        dismissCoordinator()
    }
}
