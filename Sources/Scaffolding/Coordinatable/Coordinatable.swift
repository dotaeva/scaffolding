//
//  Coordinatable.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 22.09.2025.
//

import SwiftUI
import os.log

/// The interface every coordinator shares.
///
/// Don't adopt `Coordinatable` directly. Adopt ``FlowCoordinatable``,
/// ``RootCoordinatable``, ``TabCoordinatable``, or ``SplitCoordinatable``;
/// each inherits the modal presentation, dismissal, hierarchy, and
/// restoration API below. Generic helpers constrained to `C: Coordinatable`
/// can use it too.
///
/// Presenting a typed route returns its child coordinator. Add
/// `awaiting:` to wait for a result. See <doc:ModalsAndResults> and
/// <doc:Essentials>.
///
/// ## Topics
///
/// ### Presenting and Receiving Results
///
/// - ``present(_:as:policy:)``
/// - ``present(_:as:policy:awaiting:)``
///
/// ### Closing Flows and Modals
///
/// - ``dismissCoordinator()``
/// - ``dismissCoordinator(returning:)``
/// - ``dismissPresentedModal()``
/// - ``cancelPendingModals()``
/// - ``dismissModal()``
/// - ``dismissAllModals()``
/// - ``isPresentingModal``
/// - ``pendingModalCount``
///
/// ### Rendering and Shared Appearance
///
/// - ``view``
/// - ``customize(_:)``
///
/// ### Hierarchy and Presentation
///
/// - ``parent``
/// - ``routeType``
/// - ``ancestor(ofType:)``
/// - ``hierarchyRoot``
/// - ``hierarchySnapshot()``
/// - ``debugHierarchy()``
///
/// ### Capturing and Restoring Navigation
///
/// - ``captureNavigationState(version:)``
/// - ``captureNavigationStateWithReport(version:)``
/// - ``restoreNavigationState(from:mode:)``
/// - ``restoreNavigationStateWithReport(from:mode:migrate:)``
///
/// ### Coordinator Types
///
/// - ``Destinations``
/// - ``ViewType``
/// - ``CustomizeContentView``
///
/// ### Framework Integration
///
/// - ``hasLayerNavigationCoordinatable``
@MainActor
public protocol Coordinatable: AnyObject, Identifiable {
    /// The route enum that ``Scaffoldable(codable:)``
    /// generates from the class body's route functions.
    associatedtype Destinations: Destinationable where Destinations.Owner == Self
    /// The view that renders this coordinator.
    associatedtype ViewType: View
    /// The view that ``customize(_:)`` returns.
    associatedtype CustomizeContentView: View

    var _dataId: ObjectIdentifier { get }
    /// The coordinator that hosts this one, or `nil` at the top level.
    var parent: (any Coordinatable)? { get }
    /// Whether this coordinator renders inside a `NavigationStack` owned by an
    /// ancestor flow, as a pushed child or a flow's root.
    ///
    /// The framework maintains this value.
    var hasLayerNavigationCoordinatable: Bool { get }
    /// The SwiftUI view that renders this coordinator and everything it owns.
    ///
    /// Mount the top-level coordinator's `view` once, in your scene. Don't wrap
    /// it or any route in a navigation container. See <doc:Essentials>.
    var view: ViewType { get }

    /// Whether this coordinator owns a modal request, visible or queued.
    var isPresentingModal: Bool { get }

    /// Presents a destination as a sheet or full-screen cover.
    ///
    /// The request joins this coordinator's presentation host, which shows one
    /// request at a time; later requests wait. A presented child coordinator is
    /// a new host. A route unavailable on the current OS is skipped. See
    /// <doc:ModalsAndResults>.
    ///
    /// - Parameters:
    ///   - destination: The route to present.
    ///   - type: `.sheet` (the default) or `.fullScreenCover`. On macOS a cover
    ///     renders as a sheet.
    ///   - policy: `.distinct` skips the request when this coordinator already
    ///     has one for the same case, visible or queued. Associated values are
    ///     ignored.
    /// - Returns: `self`, for chaining.
    @_disfavoredOverload
    @discardableResult
    func present(_ destination: Destinations, as type: ModalPresentationType, policy: RoutePolicy) -> Self

    /// Presents a destination and suspends until it leaves, returning its result.
    ///
    /// ```swift
    /// if let item = await present(.picker, awaiting: Item.self) { apply(item) }
    /// _ = await present(.help, awaiting: Void.self)  // wait only
    /// ```
    ///
    /// A child coordinator returns a value with ``dismissCoordinator(returning:)``;
    /// a view route returns one with ``Destination/dismiss(returning:)``. The call
    /// returns `nil` when the destination closes without a value, the value has
    /// another type, or the request is skipped. `Void.self` waits for removal
    /// only; it doesn't prove the flow succeeded.
    ///
    /// Cancelling the waiting task returns `nil` and leaves the modal open. A
    /// task that is already cancelled presents nothing.
    func present<Result>(_ destination: Destinations, as type: ModalPresentationType, policy: RoutePolicy, awaiting resultType: Result.Type) async -> Result?

    /// Wraps everything this coordinator renders.
    ///
    /// Implement it in an extension to apply shared chrome — tint, toolbars,
    /// overlays, presentation modifiers — to the coordinator's container. It is
    /// never a route; do not mark it ``Route()``. Never add a navigation container here.
    ///
    /// - Parameter view: The coordinator's rendered content.
    /// - Returns: The wrapped content.
    func customize(_ view: AnyView) -> CustomizeContentView

    /// Framework hook behind ``captureNavigationState(version:)``. Don't implement or
    /// call it.
    func _captureNavigationStateNode() -> NavigationStateNode?

    /// Framework hook behind ``restoreNavigationState(from:mode:)``. Don't
    /// implement or call it.
    func _restoreNavigationStateNode(_ node: NavigationStateNode)
}

@MainActor
public extension Coordinatable {
    /// Returns the content unchanged.
    ///
    /// Implement `customize(_:)` in an extension to wrap everything this
    /// coordinator renders.
    func customize(_ view: AnyView) -> some View {
        view
    }

    /// Removes this coordinator from its host.
    ///
    /// | Where this coordinator is | Effect |
    /// |---|---|
    /// | Pushed | Removes it and everything pushed above it |
    /// | Presented | Closes that presentation |
    /// | Root of a flow or root coordinator | Dismisses that host instead |
    /// | Tab or split column | Nothing; remove the tab or replace the column |
    /// | Top level | Nothing |
    ///
    /// Waiters on the removed route resume with `nil`; use
    /// ``dismissCoordinator(returning:)`` to deliver a value. Removed
    /// descendants resolve once, deepest and topmost first, after the branch
    /// is detached.
    func dismissCoordinator() {
        guard let parent, let storage = parent._storage else { return }
        let matches: (Destination) -> Bool = { $0.coordinatable === self }

        if let index = storage.entries.firstIndex(where: matches) {
            let entry = storage.entries[index]
            if entry.routeType.isModal {
                parent.removeOwnModals { $0.id == entry.id }
            } else {
                storage.removeEntries(from: index)
            }
        } else if storage.structuralDestinations.contains(where: matches) {
            if storage.structuralChildDismissesOwner {
                parent.dismissCoordinator()
            } else {
                Logger(subsystem: "Scaffolding", category: "Dismissal")
                    .warning("Tabs and split columns are structural. Remove the tab or replace the column on its owner.")
            }
        }
    }

    /// Removes this coordinator's most recent modal request, even a queued one.
    ///
    /// With A visible and B queued, this removes B; use
    /// ``dismissPresentedModal()`` to close A. The removed request's waiters
    /// resume with `nil`. Pushed screens stay.
    ///
    /// - Returns: `self`, for chaining.
    @discardableResult
    func dismissModal() -> Self {
        guard let last = ownModalDestinations.last else { return self }
        removeOwnModals { $0.id == last.id }
        return self
    }

    /// Removes every modal request this coordinator owns, visible or queued.
    ///
    /// Each removed branch's waiters resume with `nil`. Pushed screens stay, and
    /// so do requests owned by other coordinators, such as a pushed child flow.
    ///
    /// - Returns: `self`, for chaining.
    @discardableResult
    func dismissAllModals() -> Self {
        removeOwnModals { _ in true }
        return self
    }

    /// Removes this coordinator from its host and returns a value to the caller
    /// awaiting it.
    ///
    /// ```swift
    /// // Presenter
    /// let token = await present(.login, awaiting: AuthToken.self)
    ///
    /// // Inside LoginCoordinator
    /// dismissCoordinator(returning: token)
    /// ```
    ///
    /// Removal follows ``dismissCoordinator()``. When this coordinator is the
    /// root of a flow or root coordinator, the value goes to the route that
    /// actually leaves. A caller awaiting another type receives `nil`.
    func dismissCoordinator<Result>(returning result: Result) {
        // Structural roots dismiss through their wrappers. Deliver to the
        // route that is actually leaving its presenter, not an inner root.
        var subject: any Coordinatable = self
        while let destination = subject._owningDestination(), let owner = subject.parent {
            if let storage = owner._storage, storage.structuralChildDismissesOwner,
               storage.structuralDestinations.contains(where: { $0.id == destination.id }) {
                subject = owner
                continue
            }
            if destination.routeType != .root {
                destination.resolution.result = result
            }
            break
        }
        dismissCoordinator()
    }
}

@MainActor
extension Coordinatable {
    /// The destination in the parent's container that wraps `self`:
    /// structural destinations first, then pushes and modal requests.
    func _owningDestination() -> Destination? {
        guard let storage = parent?._storage else { return nil }
        return (storage.structuralDestinations + storage.entries)
            .first { $0.coordinatable === self }
    }
}

@MainActor
extension Coordinatable {
    /// Removes a modal destination hosted directly on this coordinator's
    /// container (Root.modals, TabItems.modals, or SplitColumns.modals) and fires its dismissal
    /// resolution. No-op for FlowCoordinatable, which manages modals
    /// through its FlowStack.
    func removeContainerModal(id: UUID, type: ModalPresentationType) {
        guard !(self is any FlowCoordinatable) else { return }
        removeOwnModals { $0.id == id && $0.pushType == type.presentationType }
    }
}

@MainActor
extension Coordinatable {
    func customizeErased(_ view: AnyView) -> AnyView {
        AnyView(customize(view))
    }
}

/// The interface of a generated `Destinations` enum.
///
/// ``Scaffoldable(codable:)`` generates the conformance.
/// Don't adopt it yourself.
@MainActor
public protocol Destinationable {
    /// The payload-free case identity, generated as `Destinations.Meta`.
    associatedtype Meta: DestinationMeta
    /// The coordinator that declares these routes.
    associatedtype Owner

    /// This case without its associated values.
    var meta: Meta { get }

    /// Whether the current OS supports this route.
    ///
    /// Routes marked `@available` report it at runtime. Presentation skips an
    /// unavailable route; restoration reports and skips it.
    var isAvailable: Bool { get }

    /// Builds the ``Destination`` for this case, owned by `instance`.
    @MainActor func value(for instance: Owner) -> Destination
}

@MainActor
public extension Destinationable {
    var isAvailable: Bool { true }
}

@MainActor
extension Destinationable {
    /// Creates a ``Destination`` and records the enum value it was
    /// resolved from, so navigation state can be captured later.
    func resolvedValue(for instance: Owner) -> Destination {
        var destination = value(for: instance)
        destination.source = self
        return destination
    }
}

/// Structural destinations have nothing to fall back to, so an unavailable
/// one is left empty and reported instead of trapping in the route factory.
@MainActor
func _isAvailableInitially<Route: Destinationable>(_ route: Route, as role: String) -> Bool {
    guard !route.isAvailable else { return true }
    Logger(subsystem: "Scaffolding", category: "Hierarchy")
        .fault("Scaffolding: the initial \(role, privacy: .public) route \(String(describing: route.meta), privacy: .public) is unavailable on this OS and was left empty. Check isAvailable before seeding it.")
    return false
}
