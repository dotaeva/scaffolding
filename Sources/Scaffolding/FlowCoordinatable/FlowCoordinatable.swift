//
//  FlowCoordinatable.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 22.09.2025.
//

import SwiftUI
import Observation
import os.log

/// A coordinator that owns a push stack, rendered as a `NavigationStack`.
///
/// Declare a ``FlowStack`` and route functions in the class body;
/// ``Scaffoldable(codable:)`` generates the `Destinations` enum.
///
/// ```swift
/// @MainActor @Observable @Scaffoldable
/// final class HomeCoordinator: @MainActor FlowCoordinatable {
///     var stack = FlowStack<HomeCoordinator>(root: .home)
///
///     @Route func home() -> some View { HomeView() }
///     @Route func detail(id: Int) -> some View { DetailView(id: id) }
/// }
/// ```
///
/// Push with ``route(to:policy:)``, go back with ``pop()``, and present with
/// ``Coordinatable/present(_:as:policy:)``. A pushed child flow shares this
/// stack; a presented child gets its own. See <doc:Flows> and
/// <doc:Essentials>.
///
/// ## Topics
///
/// ### Pushing and Receiving Results
///
/// - ``route(to:policy:)``
/// - ``route(to:policy:awaiting:)``
///
/// ### Going Back
///
/// - ``pop()``
/// - ``pop(_:)``
/// - ``popToRoot()``
/// - ``popToFirst(_:)``
/// - ``popToLast(_:)``
///
/// ### Changing the Root
///
/// - ``setRoot(_:animation:)``
///
/// ### Presenting and Receiving Results
///
/// - ``Coordinatable/present(_:as:policy:)``
/// - ``Coordinatable/present(_:as:policy:awaiting:)``
///
/// ### Closing Flows and Modals
///
/// - ``Coordinatable/dismissCoordinator()``
/// - ``Coordinatable/dismissCoordinator(returning:)``
/// - ``Coordinatable/dismissPresentedModal()``
/// - ``Coordinatable/cancelPendingModals()``
/// - ``Coordinatable/dismissModal()``
/// - ``Coordinatable/dismissAllModals()``
/// - ``Coordinatable/isPresentingModal``
/// - ``Coordinatable/pendingModalCount``
///
/// ### Reading Navigation State
///
/// - ``stack``
/// - ``depth``
/// - ``topDestination``
/// - ``isInStack(_:)``
/// - ``count(of:)``
///
/// ### Transition Animation
///
/// - ``setTransitionAnimation(_:)``
///
/// ### Type-Erased State
///
/// - ``anyStack``
@MainActor
public protocol FlowCoordinatable: Coordinatable where ViewType == FlowCoordinatableView {
    /// The flow's navigation state.
    ///
    /// Read it to inspect the flow; change it through the coordinator's methods.
    var stack: FlowStack<Self> { get }

    /// The stack as a read-only ``AnyFlowStack``.
    var anyStack: any AnyFlowStack { get }
}

@MainActor
public extension FlowCoordinatable {
    var _dataId: ObjectIdentifier {
        stack.id
    }

    var anyStack: any AnyFlowStack {
        stack.setup(for: self)
        return stack
    }

    /// The rendered flow and everything below it.
    ///
    /// Show the top-level coordinator's `view` once, usually in a `WindowGroup`.
    /// Child coordinators render through their parent.
    var view: FlowCoordinatableView {
        stack.setup(for: self)
        return .init(coordinator: self)
    }

    var parent: (any Coordinatable)? {
        stack.parent
    }

    var hasLayerNavigationCoordinatable: Bool {
        stack.hasLayerNavigationCoordinator
    }

    /// Sets the default animation for this coordinator's navigation changes.
    /// Pass `nil` to disable it.
    ///
    /// Covers root changes, pushes, pops, and modal changes. Override it for a
    /// chain with ``withNavigationTransaction(animation:_:)``.
    func setTransitionAnimation(_ animation: Animation?) {
        stack.animation = animation
    }
}

@MainActor
extension FlowCoordinatable {
    func bindingStack(for presentationType: PresentationType) -> Binding<[Destination]> {
        guard presentationType == .push else {
            return .constant([])
        }

        return .init {
            self.flattenDestinations(for: presentationType)
        } set: { newValue in
            self.reconstructDestinations(from: newValue, for: presentationType)
        }
    }
}

@MainActor
extension FlowCoordinatable {
    func modalDestinations(for presentationType: PresentationType) -> [Destination] {
        orderedModalDestinations().filter { $0.pushType == presentationType }
    }

    func orderedModalDestinations() -> [Destination] {
        var flattened: [Destination] = []

        if let rootDest = self._resolvedStack.root {
            traverseCoordinatable(rootDest.coordinatable) { nestedFlow in
                flattened.append(contentsOf: nestedFlow.orderedModalDestinations())
            }
        }

        for destination in self._resolvedStack.destinations {
            if destination.routeType.isModal {
                flattened.append(destination)
            }

            if destination.pushType == .push {
                traverseCoordinatable(destination.coordinatable) { nestedFlow in
                    flattened.append(contentsOf: nestedFlow.orderedModalDestinations())
                }
            }
        }

        return flattened
    }

    func removeModalDestination(withId id: UUID, type: PresentationType) {
        if let rootDest = self._resolvedStack.root {
            traverseCoordinatable(rootDest.coordinatable) { nestedFlow in
                nestedFlow.removeModalDestination(withId: id, type: type)
            }
        }

        removeOwnModals { $0.id == id && $0.pushType == type }

        for destination in _resolvedStack.destinations where destination.pushType == .push {
            traverseCoordinatable(destination.coordinatable) { nestedFlow in
                nestedFlow.removeModalDestination(withId: id, type: type)
            }
        }
    }
}

@MainActor
private extension FlowCoordinatable {
    private func flattenDestinations(for presentationType: PresentationType) -> [Destination] {
        var flattened: [Destination] = []

        func flattenRecursively(_ destinations: [Destination]) {
            for destination in destinations {
                guard destination.pushType != .sheet && destination.pushType != .fullScreenCover else {
                    continue
                }

                if destination.pushType == presentationType {
                    flattened.append(destination)
                }

                if destination.pushType == .push {
                    traverseCoordinatable(destination.coordinatable) { nestedFlow in
                        if let rootDest = nestedFlow._resolvedStack.root {
                            traverseRoots(rootDest.coordinatable)
                        }
                        flattenRecursively(nestedFlow._resolvedStack.destinations)
                    }
                }
            }
        }

        func traverseRoots(_ coordinatable: (any Coordinatable)?) {
            guard let coordinatable = coordinatable else {
                return
            }

            if let flowCoordinator = coordinatable as? any FlowCoordinatable {
                if flowCoordinator.hasLayerNavigationCoordinatable {
                    if let rootDest = flowCoordinator._resolvedStack.root {
                        traverseRoots(rootDest.coordinatable)
                    }

                    flattenRecursively(flowCoordinator._resolvedStack.destinations)
                }
            } else {
                // A root or tab coordinator passes the stack on to its
                // root or selected tab.
                traverseRoots(coordinatable._resolvedStorage?.forwardedDestination?.coordinatable)
            }
        }

        if let rootDest = self._resolvedStack.root {
            traverseRoots(rootDest.coordinatable)
        }

        flattenRecursively(self._resolvedStack.destinations)

        return flattened
    }

    private func reconstructDestinations(from flattenedDestinations: [Destination], for presentationType: PresentationType) {
        var flatIndex = 0

        /// Destinations the incoming path no longer contains.
        ///
        /// SwiftUI writes a shorter path whenever the user navigates back —
        /// the back button, the back swipe, a long-press "pop to root".
        /// Those destinations are just as gone as after a programmatic
        /// `pop()`, so they owe any suspended awaiting caller a
        /// resolution. Collected while the arrays are rebuilt and resolved
        /// once at the end, so callers observe a settled hierarchy rather than a half-reconstructed one.
        var dropped: [Destination] = []

        func collectDropped(_ destination: Destination) {
            dropped.append(destination)
        }

        func reconstructRecursively(for coordinator: any FlowCoordinatable) -> [Destination] {
            var newDestinations: [Destination] = []

            for originalDestination in coordinator._resolvedStack.destinations {
                if originalDestination.pushType == .sheet || originalDestination.pushType == .fullScreenCover {
                    newDestinations.append(originalDestination)
                    continue
                }

                if originalDestination.pushType == presentationType {
                    if flatIndex < flattenedDestinations.count {
                        let flatDest = flattenedDestinations[flatIndex]

                        if flatDest.id == originalDestination.id {
                            newDestinations.append(flatDest)
                            flatIndex += 1

                            if originalDestination.pushType == .push {
                                traverseCoordinatable(originalDestination.coordinatable) { nestedFlow in
                                    if let rootDest = nestedFlow._resolvedStack.root {
                                        traverseAndReconstructRoots(rootDest.coordinatable)
                                    }
                                    let reconstructedNested = reconstructRecursively(for: nestedFlow)
                                    nestedFlow._resolvedStack.destinations = reconstructedNested
                                }
                            }
                        } else {
                            collectDropped(originalDestination)
                        }
                    } else {
                        collectDropped(originalDestination)
                    }
                } else {
                    newDestinations.append(originalDestination)
                }
            }

            return newDestinations
        }

        func traverseAndReconstructRoots(_ coordinatable: (any Coordinatable)?) {
            guard let coordinatable = coordinatable else {
                return
            }

            if let flowCoordinator = coordinatable as? any FlowCoordinatable {
                if flowCoordinator.hasLayerNavigationCoordinatable {
                    if let rootDest = flowCoordinator._resolvedStack.root {
                        traverseAndReconstructRoots(rootDest.coordinatable)
                    }

                    if flatIndex < flattenedDestinations.count || !flowCoordinator._resolvedStack.destinations.isEmpty {
                        let reconstructed = reconstructRecursively(for: flowCoordinator)
                        flowCoordinator._resolvedStack.destinations = reconstructed
                    } else {
                        flowCoordinator._resolvedStack.destinations = []
                    }
                }
            } else {
                traverseAndReconstructRoots(coordinatable._resolvedStorage?.forwardedDestination?.coordinatable)
            }
        }

        if let rootDest = self._resolvedStack.root {
            traverseAndReconstructRoots(rootDest.coordinatable)
        }

        let reconstructed = reconstructRecursively(for: self)
        self._resolvedStack.destinations = reconstructed

        // Topmost first, matching the order the programmatic pop family
        // resolves in. `resolveDismissal()` is single-shot, so a
        // destination already resolved by a `pop()` that SwiftUI is only
        // now catching up with is a no-op here.
        resolveDismissals(dropped)
    }
}

@MainActor
private extension FlowCoordinatable {
    func traverseCoordinatable(_ coordinatable: (any Coordinatable)?, action: (any FlowCoordinatable) -> Void) {
        guard let coordinatable = coordinatable else { return }

        if let flowCoordinator = coordinatable as? any FlowCoordinatable {
            action(flowCoordinator)
        } else {
            // A root or tab coordinator passes the stack on to its root or
            // selected tab; a split column starts a stack of its own.
            traverseCoordinatable(coordinatable._resolvedStorage?.forwardedDestination?.coordinatable, action: action)
        }
    }
}

@MainActor
public extension FlowCoordinatable {
    /// Replaces the flow's root and removes every pushed and presented entry.
    ///
    /// The new root is built fresh, even for the same case. Removed entries
    /// resume their waiters with `nil`.
    ///
    /// - Parameters:
    ///   - destination: The new root.
    ///   - animation: An animation for this change, or `nil` for the default.
    /// - Returns: `self`, for chaining.
    // Typed-route overloads generated in the class body must win
    // for the same leading-dot spelling, so this untyped form steps aside.
    @_disfavoredOverload
    @discardableResult
    func setRoot(_ destination: Destinations, animation: Animation? = nil) -> Self {
        _ = performSetRoot(destination, animation: animation)
        return self
    }

    /// Pushes a destination onto the stack.
    ///
    /// To present modally, use ``Coordinatable/present(_:as:policy:)``. To wait
    /// for a result, use ``route(to:policy:awaiting:)``.
    ///
    /// - Parameters:
    ///   - destination: The destination to push.
    ///   - policy: ``RoutePolicy/distinct`` skips the push when the same case is
    ///     already on top. Defaults to ``RoutePolicy/always``.
    /// - Returns: `self`, for chaining.
    // Typed-route overloads generated in the class body must win
    // for the same leading-dot spelling, so this untyped form steps aside.
    @_disfavoredOverload
    @discardableResult
    func route(
        to destination: Destinations,
        policy: RoutePolicy = .always
    ) -> Self {
        guard !policySkips(destination, policy: policy, as: .push) else { return self }
        performRoute(to: destination, as: .push)
        return self
    }

    /// Removes the last pushed or presented entry.
    ///
    /// The last entry may be a modal. On an empty stack, this dismisses the
    /// coordinator instead. Use ``pop(_:)`` to stop at the root, or
    /// ``Coordinatable/dismissPresentedModal()`` to close only the visible modal.
    ///
    /// - Returns: `self`, for chaining.
    @discardableResult
    func pop() -> Self {
        stack.setup(for: self)
        stack.pop()
        return self
    }

    /// Removes every pushed and presented entry above the root.
    ///
    /// - Returns: `self`, for chaining.
    @discardableResult
    func popToRoot() -> Self {
        stack.setup(for: self)
        stack.popToRoot()
        return self
    }

    /// Returns to the first entry matching a case and removes everything above it.
    ///
    /// Checks the root first, then entries from the bottom. Does nothing when
    /// no entry matches.
    ///
    /// - Parameter destination: The case to return to.
    /// - Returns: `self`, for chaining.
    @_disfavoredOverload
    @discardableResult
    func popToFirst(_ destination: Destinations.Meta) -> Self {
        stack.setup(for: self)
        _ = stack.popToFirst(destination)
        return self
    }

    /// Returns to the last entry matching a case and removes everything above it.
    ///
    /// Falls back to the root when only the root matches. Does nothing when no
    /// entry matches.
    ///
    /// - Parameter destination: The case to return to.
    /// - Returns: `self`, for chaining.
    @_disfavoredOverload
    @discardableResult
    func popToLast(_ destination: Destinations.Meta) -> Self {
        stack.setup(for: self)
        _ = stack.popToLast(destination)
        return self
    }

    /// Returns whether a pushed or presented entry matches a case.
    ///
    /// The root is not checked. Associated values are ignored.
    func isInStack(_ destination: Destinations.Meta) -> Bool {
        _resolvedStack.destinations.contains { $0.matches(destination) }
    }

    /// The number of screens pushed above the root.
    ///
    /// Modals are not counted. `0` means the flow shows its root.
    var depth: Int {
        _resolvedStack.destinations.count { $0.pushType == .push }
    }

    /// The case of the top pushed screen, or of the root when nothing is pushed.
    ///
    /// Modals are ignored.
    var topDestination: Destinations.Meta? {
        if let last = _resolvedStack.destinations.last(where: { $0.pushType == .push }) {
            return last.meta as? Destinations.Meta
        }
        return _resolvedStack.root?.meta as? Destinations.Meta
    }

    /// The number of pushed and presented entries matching a case.
    ///
    /// The root is not counted. Associated values are ignored.
    func count(of destination: Destinations.Meta) -> Int {
        _resolvedStack.destinations.count { $0.matches(destination) }
    }

    /// Removes up to `count` entries from the top of the stack.
    ///
    /// Stops at the root; unlike ``pop()``, it never dismisses the coordinator.
    ///
    /// - Parameter count: The maximum number of entries to remove.
    /// - Returns: `self`, for chaining.
    @discardableResult
    func pop(_ count: Int) -> Self {
        stack.setup(for: self)
        stack.pop(count: count)
        return self
    }
}

@MainActor
extension FlowCoordinatable {
    /// Replaces the root and clears the stack. Returns `nil` when the route
    /// is unavailable on this OS, leaving the flow as it was.
    func performSetRoot(_ destination: Destinations, animation: Animation?) -> Destination? {
        guard destination.isAvailable else { return nil }
        stack.setup(for: self)
        return stack.setRoot(root: destination.resolvedValue(for: self), animation: animation)
    }

    func makePushDestination(for destination: Destinations) -> Destination {
        stack.setup(for: self)
        var dest = destination.resolvedValue(for: self)

        dest.pushType = .push
        dest.routeType = .push
        _warnIfSplitInsideNavigationStack(dest.coordinatable)
        dest.coordinatable?.attach(to: self, navigationLayer: true, presentation: .push)

        return dest
    }

    @discardableResult
    func performRoute(
        to destination: Destinations,
        as pushType: PresentationType
    ) -> Destination {
        if pushType != .push {
            return performPresent(destination, as: pushType == .sheet ? .sheet : .fullScreenCover)
        }
        let dest = makePushDestination(for: destination)

        stack.push(destination: dest)

        return dest
    }

    /// Whether a `.distinct` policy should skip this navigation request.
    func policySkips(
        _ destination: Destinations,
        policy: RoutePolicy,
        as pushType: PresentationType
    ) -> Bool {
        guard pushType == .push else { return modalPolicySkips(destination, policy: policy) }
        guard destination.isAvailable else { return true }
        stack.setup(for: self)
        guard case .distinct = policy else { return false }

        return topDestination == destination.meta
    }
}

// MARK: - Typed child resolution

@MainActor
public extension FlowCoordinatable {
    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _route<T: Coordinatable>(
        to destination: Destinations,
        policy: RoutePolicy = .always,
        expecting coordinatorType: T.Type
    ) -> T? {
        guard !policySkips(destination, policy: policy, as: .push) else { return nil }
        let dest = performRoute(to: destination, as: .push)
        return dest.coordinatable as? T
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _setRoot<T: Coordinatable>(
        _ destination: Destinations,
        animation: Animation? = nil,
        expecting coordinatorType: T.Type
    ) -> T? {
        performSetRoot(destination, animation: animation)?.coordinatable as? T
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _popToFirst<T: Coordinatable>(
        _ destination: Destinations.Meta,
        expecting coordinatorType: T.Type
    ) -> T? {
        stack.setup(for: self)
        return stack.popToFirst(destination)?.coordinatable as? T
    }

    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _popToLast<T: Coordinatable>(
        _ destination: Destinations.Meta,
        expecting coordinatorType: T.Type
    ) -> T? {
        stack.setup(for: self)
        return stack.popToLast(destination)?.coordinatable as? T
    }
}

// MARK: - Awaitable navigation

@MainActor
public extension FlowCoordinatable {
    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _route<T: Coordinatable, Result>(
        to destination: Destinations,
        policy: RoutePolicy = .always,
        expecting coordinatorType: T.Type,
        awaiting resultType: Result.Type
    ) -> (coordinator: T?, result: @MainActor () async -> Result?) {
        guard !Task.isCancelled,
              !policySkips(destination, policy: policy, as: .push) else {
            return (nil, { nil })
        }
        let dest = performRoute(to: destination, as: .push)
        return (dest.coordinatable as? T, dest.resolution.resultWaiter(for: resultType))
    }

    /// Pushes a destination and suspends until it leaves, returning its result.
    ///
    /// A screen returns a value with ``Destination/dismiss(returning:)``; a child
    /// coordinator uses ``Coordinatable/dismissCoordinator(returning:)``.
    ///
    /// ```swift
    /// let item = await route(to: .picker, awaiting: Item.self)
    /// ```
    ///
    /// - Parameters:
    ///   - destination: The destination to push.
    ///   - policy: A ``RoutePolicy/distinct`` skip returns `nil` immediately.
    ///   - resultType: The expected result type. Use `Void.self` to wait only.
    /// - Returns: The result, or `nil` for a back action or ``pop()``, a type
    ///   mismatch, a skipped push, or cancellation. Cancellation leaves the
    ///   screen in place.
    func route<Result>(
        to destination: Destinations,
        policy: RoutePolicy = .always,
        awaiting resultType: Result.Type
    ) async -> Result? {
        guard !Task.isCancelled else { return nil }
        guard !policySkips(destination, policy: policy, as: .push) else { return nil }
        let dest = performRoute(to: destination, as: .push)
        await dest.resolution.awaitResolution()
        return Task.isCancelled ? nil : dest.resolution.result as? Result
    }
}

/// Hosts a flow's `NavigationStack`, activating the live path binding
/// only after the stack's first appearance.
///
/// `NavigationStack` drops a path that is non-empty on its very first
/// render — before `navigationDestination` has registered — and writes an
/// empty path back through the binding, silently erasing the pushed
/// state (observed on the iOS 27 beta; a deep link that replaces a
/// split-view column and pushes into the fresh flow in one shot lost
/// the push). Rendering the first frame with an empty constant path and
/// switching to the real binding on appear lands seeded paths reliably;
/// the activation is non-animated, and ordinary flows (empty initial
/// path) are unaffected.
private struct FlowNavigationStackView: View {
    let coordinator: any FlowCoordinatable
    let rootView: AnyView
    let destinationContent: (Destination) -> AnyView

    @State private var pathActive = false

    var body: some View {
        NavigationStack(
            path: pathActive ? coordinator.bindingStack(for: .push) : .constant([])
        ) {
            rootView
                .navigationDestination(for: Destination.self, destination: destinationContent)
        }
        .onAppear {
            guard !pathActive else { return }
            // One extra runloop hop: inside a NavigationSplitView column
            // the stack's onAppear can fire while the split view is still
            // installing the column, and a path applied in that window is
            // discarded (observed on the iOS 27 beta when swapping the
            // split style back to the native container).
            Task { @MainActor in
                guard !pathActive else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    pathActive = true
                }
            }
        }
    }
}

/// The view that renders a ``FlowCoordinatable``.
///
/// Get it from the coordinator's ``Coordinatable/view``; don't create it directly.
public struct FlowCoordinatableView: CoordinatableView {
    private let _coordinator: any FlowCoordinatable

    public var coordinator: any Coordinatable {
        _coordinator
    }

    init(coordinator: any FlowCoordinatable) {
        self._coordinator = coordinator
    }

    @ViewBuilder
    private func coordinatorView() -> some View {
        if let rootView = _coordinator._resolvedStack.root?.view {
            flowCoordinatableView(view: AnyView(rootView))
        } else if let c = _coordinator._resolvedStack.root?.coordinatable {
            flowCoordinatableView(view: AnyView(c.view))
        } else {
            EmptyView()
        }
    }

    private func flowCoordinatableView(view: AnyView) -> some View {
        FlowNavigationStackView(
            coordinator: _coordinator,
            rootView: view,
            destinationContent: { AnyView(self.wrappedView($0)) }
        )
        // Reset the stack identity when the root changes so that SwiftUI
        // drops any stale internal navigation state (e.g. lingering
        // navigation bar from a previous root's deep push hierarchy). The
        // reset also re-arms the deferred path activation in
        // `FlowNavigationStackView`.
        .id(_coordinator._resolvedStack.root?.id)
        // The stack's host shows the front request of every flow sharing it.
        .applyContainerModals(
            destinations: _coordinator.orderedModalDestinations(),
            onDismissSheet: { _coordinator.removeModalDestination(withId: $0, type: .sheet) },
            onDismissFullScreenCover: { _coordinator.removeModalDestination(withId: $0, type: .fullScreenCover) },
            modalContent: wrappedView
        )
    }

    public var body: some View {
        _coordinator.customize(
            AnyView(
                Group {
                    if _coordinator._resolvedStack.hasLayerNavigationCoordinator {
                        Group {
                            if let rootView = _coordinator._resolvedStack.root?.view {
                                AnyView(rootView)
                            } else if let c = _coordinator._resolvedStack.root?.coordinatable {
                                AnyView(c.view)
                                    .environmentCoordinatable(c)
                            } else {
                                EmptyView()
                            }
                        }
                        // A new root owns fresh view state even when this flow
                        // shares an ancestor's native navigation stack.
                        .id(_coordinator._resolvedStack.root?.id)
                    } else {
                        coordinatorView()
                    }
                }
            )
        )
        .environmentCoordinatable(_coordinator)
        .id(_coordinator._resolvedStack.id)
    }
}

@MainActor
extension FlowCoordinatable {
    var _stack: any _MutableFlowStack { stack }
    var _resolvedStack: any _MutableFlowStack {
        stack.setup(for: self)
        return stack
    }
}
