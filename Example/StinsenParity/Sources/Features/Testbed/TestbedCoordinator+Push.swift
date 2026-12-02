import SwiftUI
import Scaffolding

// MARK: - Push, replace, pop

extension TestbedCoordinator {
    /// A different label each time.
    func pushScreen() {
        route(to: .screen(label: "Screen \(count(of: .screen) + 1)"))
    }

    /// `.distinct` skips the push when the same *case* is already on top —
    /// tap it twice and only the first lands.
    func pushDistinct() {
        route(to: .screen(label: "Distinct"), policy: .distinct)
    }

    /// Pushes a whole child coordinator onto this stack. It shares the
    /// NavigationStack, so its own pushes continue the same stack.
    func pushChild() {
        route(to: .childTestbed, policy: .distinct)
    }

    /// Swaps the top screen, so "back" skips the one replaced.
    func replaceTop() {
        // Two separate mutations, not an atomic replacement; skipped while
        // a modal is queued, because `pop()` would remove that instead.
        guard !isPresentingModal else { return }
        if depth > 0 { pop() }
        route(to: .screen(label: "Replaced"))
    }

    /// Swaps this flow's root and clears everything above it.
    ///
    /// The catch worth demonstrating: this destroys the screen holding the
    /// button that would swap it back. So the way back ships with the
    /// action — on the toast for the next few seconds, and permanently on
    /// the new root screen, which asks ``isRootSwapped`` whether it is
    /// standing where the testbed used to be.
    func swapRoot() {
        setRoot(.screen(label: "New root"))
        toasts.show(
            "Root swapped — the testbed is gone",
            symbol: "arrow.2.squarepath",
            actionTitle: "Undo"
        ) { [weak self] in
            self?.restoreRoot()
        }
    }

    func restoreRoot() {
        setRoot(.testbed)
    }

    /// True when `setRoot` replaced the testbed root with a leaf screen.
    ///
    /// `topDestination` reports the *root's* meta once nothing is pushed,
    /// so this is "the flow is at its root, and that root is a screen".
    var isRootSwapped: Bool {
        depth == 0 && topDestination == .screen
    }
}
