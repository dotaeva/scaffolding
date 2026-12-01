import SwiftUI

@MainActor
public extension Coordinatable {
    /// Whether this coordinator owns a modal request, visible or queued.
    var isPresentingModal: Bool { !ownModalDestinations.isEmpty }

    // Typed-route overloads generated in the class body must win
    // for the same leading-dot spelling, so this untyped form steps aside.
    @_disfavoredOverload
    @discardableResult
    func present(
        _ destination: Destinations,
        as type: ModalPresentationType = .sheet,
        policy: RoutePolicy = .always
    ) -> Self {
        _ = makeModal(destination, as: type, policy: policy)
        return self
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _present<T: Coordinatable>(
        _ destination: Destinations,
        as type: ModalPresentationType = .sheet,
        policy: RoutePolicy = .always,
        expecting coordinatorType: T.Type
    ) -> T? {
        makeModal(destination, as: type, policy: policy)?.coordinatable as? T
    }

    func present<Result>(
        _ destination: Destinations,
        as type: ModalPresentationType = .sheet,
        policy: RoutePolicy = .always,
        awaiting resultType: Result.Type
    ) async -> Result? {
        guard !Task.isCancelled, let destination = makeModal(destination, as: type, policy: policy) else { return nil }
        return await destination.resolution.resultWaiter(for: resultType)()
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _present<T: Coordinatable, Result>(
        _ destination: Destinations,
        as type: ModalPresentationType = .sheet,
        policy: RoutePolicy = .always,
        expecting coordinatorType: T.Type,
        awaiting resultType: Result.Type
    ) -> (coordinator: T?, result: @MainActor () async -> Result?) {
        guard !Task.isCancelled, let destination = makeModal(destination, as: type, policy: policy) else { return (nil, { nil }) }
        return (destination.coordinatable as? T, destination.resolution.resultWaiter(for: resultType))
    }

    /// Closes the visible request of this coordinator's presentation host.
    ///
    /// The next queued request, if any, then shows. In a shared flow stack the
    /// visible request may belong to a nested flow; this closes it anyway. Its
    /// waiters resume with `nil`. Does nothing when the host has no requests.
    ///
    /// - Returns: `self`, for chaining.
    @discardableResult
    func dismissPresentedModal() -> Self {
        guard let destination = presentationQueue.first else { return self }
        destination.parent?.removeOwnModals { $0.id == destination.id }
        return self
    }

    /// Removes this coordinator's requests that wait behind the host's visible
    /// request.
    ///
    /// The visible request stays. Each removed request's waiters resume with
    /// `nil`, as for an ordinary dismissal.
    ///
    /// - Returns: `self`, for chaining.
    @discardableResult
    func cancelPendingModals() -> Self {
        let presentedID = presentationQueue.first?.id
        removeOwnModals { $0.id != presentedID }
        return self
    }

    /// The number of this coordinator's requests waiting behind the host's
    /// visible request.
    var pendingModalCount: Int {
        let presentedID = presentationQueue.first?.id
        return ownModalDestinations.count { $0.id != presentedID }
    }
}

@MainActor
extension Coordinatable {
    var ownModalDestinations: [Destination] { _resolvedStorage?.ownModals ?? [] }

    var presentationQueue: [Destination] {
        if let flow = self as? any FlowCoordinatable {
            var host = flow
            var current: any Coordinatable = flow
            var visited = Set<ObjectIdentifier>()
            while current.hasLayerNavigationCoordinatable,
                  visited.insert(ObjectIdentifier(current)).inserted,
                  let parent = current.parent {
                if let parentFlow = parent as? any FlowCoordinatable { host = parentFlow }
                current = parent
            }
            return host.orderedModalDestinations()
        }
        return ownModalDestinations
    }

    func makeModal(
        _ route: Destinations,
        as type: ModalPresentationType,
        policy: RoutePolicy
    ) -> Destination? {
        guard !modalPolicySkips(route, policy: policy) else { return nil }
        return performPresent(route, as: type)
    }

    func modalPolicySkips(_ route: Destinations, policy: RoutePolicy) -> Bool {
        guard route.isAvailable else { return true }
        guard case .distinct = policy else { return false }
        return ownModalDestinations.contains { $0.matches(route.meta) }
    }

    /// Shared by ordinary and restored presentations.
    /// Callers check availability and policy before constructing a destination.
    @discardableResult
    func performPresent(
        _ route: Destinations,
        as type: ModalPresentationType
    ) -> Destination {
        // Resolve initial state before running the requested route factory.
        let storage = _resolvedStorage
        var destination = route.resolvedValue(for: self)
        destination.pushType = type.presentationType
        destination.routeType = .from(presentationType: type.presentationType)
        destination.coordinatable?.attach(to: self, navigationLayer: false, presentation: type.presentationType)
        withNavigationAnimation { storage?.entries.append(destination) }
        return destination
    }

    func removeOwnModals(where shouldRemove: (Destination) -> Bool) {
        guard let storage = _resolvedStorage else { return }
        let removed = storage.ownModals.filter(shouldRemove)
        guard !removed.isEmpty else { return }
        let ids = Set(removed.map(\.id))
        withNavigationAnimation { storage.entries.removeAll { ids.contains($0.id) } }
        resolveDismissals(removed)
    }

    @discardableResult
    func withNavigationAnimation<Value>(_ body: () -> Value) -> Value {
        guard let storage = _storage else { return body() }
        return withScaffoldingAnimation(storage.animation, body)
    }
}
