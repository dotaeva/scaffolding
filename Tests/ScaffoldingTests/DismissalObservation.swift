//
//  DismissalObservation.swift
//  ScaffoldingTests
//
//  Test-only helpers that observe a destination leaving through the same
//  channel `route(to:awaiting:)` and `present(_:awaiting:)` wait on.
//

import SwiftUI
@testable import Scaffolding

@MainActor
extension FlowCoordinatable {
    /// Pushes synchronously and runs `body` once the destination has left.
    /// `body` runs on a later main-actor turn; call ``settle()`` before
    /// asserting on its effects.
    @discardableResult
    func route(
        to destination: Destinations,
        policy: RoutePolicy = .always,
        whenDismissed body: @escaping @MainActor () -> Void
    ) -> Self {
        guard !policySkips(destination, policy: policy, as: .push) else { return self }
        observeDismissal(of: performRoute(to: destination, as: .push), body)
        return self
    }
}

@MainActor
extension Coordinatable {
    /// Presents synchronously and runs `body` once the modal has left.
    /// `body` runs on a later main-actor turn; call ``settle()`` before
    /// asserting on its effects.
    @discardableResult
    func present(
        _ destination: Destinations,
        as type: ModalPresentationType = .sheet,
        policy: RoutePolicy = .always,
        whenDismissed body: @escaping @MainActor () -> Void
    ) -> Self {
        if let modal = makeModal(destination, as: type, policy: policy) {
            observeDismissal(of: modal, body)
        }
        return self
    }
}

@MainActor
private func observeDismissal(of destination: Destination, _ body: @escaping @MainActor () -> Void) {
    let wait = destination.resolution.resultWaiter(for: Void.self)
    Task { @MainActor in
        _ = await wait()
        body()
    }
}

/// Gives suspended awaiting callers their turn on the main actor.
@MainActor
func settle() async {
    for _ in 0..<20 { await Task.yield() }
}
