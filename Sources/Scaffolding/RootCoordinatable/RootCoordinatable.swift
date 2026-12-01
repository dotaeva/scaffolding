//
//  RootCoordinatable.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 26.09.2025.
//

import SwiftUI
import Observation

/// A coordinator that shows one root branch and swaps it as a whole.
///
/// Use it at the top of an app to switch between states such as signed out
/// and signed in. Declare a ``Root`` container and class-body routes:
///
/// ```swift
/// @MainActor @Observable @Scaffoldable
/// final class AppCoordinator: @MainActor RootCoordinatable {
///     var root = Root<AppCoordinator>(root: .login)
///
///     @Route func login() -> any Coordinatable { LoginCoordinator() }
///     @Route func main() -> any Coordinatable { MainTabCoordinator() }
/// }
/// ```
///
/// ``setRoot(_:animation:)`` removes the current branch and builds a fresh
/// one. Modals presented by this coordinator stay until you dismiss them.
/// See <doc:RootSwitching> and <doc:DeepLinking>.
///
/// ## Topics
///
/// ### Changing the Root
///
/// - ``setRoot(_:animation:)``
/// - ``isRoot(_:)``
/// - ``root``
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
/// ### Transition Animation
///
/// - ``setTransitionAnimation(_:)``
///
/// ### Type-Erased State
///
/// - ``anyRoot``
@MainActor
public protocol RootCoordinatable: Coordinatable where ViewType == RootCoordinatableView {
    /// The container holding the current root and this coordinator's modals.
    ///
    /// Seed it with ``Root/init(root:)``; change it through the coordinator.
    var root: Root<Self> { get }

    /// The root container as a read-only, type-erased value.
    var anyRoot: any AnyRoot { get }
}

@MainActor
public extension RootCoordinatable {
    var _dataId: ObjectIdentifier {
        root.id
    }

    var anyRoot: any AnyRoot {
        root.setup(for: self)
        return root
    }

    /// The rendered root coordinator and everything below it.
    ///
    /// Show the top-level coordinator's `view` once, usually in a `WindowGroup`.
    /// Child coordinators render through their parent.
    var view: RootCoordinatableView {
        root.setup(for: self)
        return .init(coordinator: self)
    }

    var parent: (any Coordinatable)? {
        root.parent
    }

    var hasLayerNavigationCoordinatable: Bool {
        root.hasLayerNavigationCoordinator
    }
}

@MainActor
public extension RootCoordinatable {
    /// Replaces the root branch with a fresh destination.
    ///
    /// The old branch and its descendants are removed, and their awaiting
    /// callers resume with `nil`. A new destination is built even when the
    /// case is unchanged; check ``isRoot(_:)`` first to keep the current one.
    /// Modals presented by this coordinator stay; call
    /// ``Coordinatable/dismissAllModals()`` to clear them.
    ///
    /// - Parameters:
    ///   - destination: The new root.
    ///   - animation: An animation for this swap. `nil` uses the default.
    /// - Returns: `self`, for chaining.
    // Typed-route overloads generated in the class body must win
    // for the same leading-dot spelling, so this untyped form steps aside.
    @_disfavoredOverload
    @discardableResult
    func setRoot(_ destination: Destinations, animation: Animation? = nil) -> Self {
        _ = performSetRoot(destination, animation: animation)
        return self
    }

    /// Returns whether the current root is the given case.
    ///
    /// Compares the case only, not its associated values.
    func isRoot(_ destination: Destinations.Meta) -> Bool {
        _resolvedRoot.root?.matches(destination) ?? false
    }
}

// MARK: - Typed child resolution

@MainActor
public extension RootCoordinatable {
    /// Implementation detail of the typed overloads `@Scaffoldable` generates
    /// for typed routes. Call the route with a leading dot instead.
    func _setRoot<T: Coordinatable>(
        _ destination: Destinations,
        animation: Animation? = nil,
        expecting coordinatorType: T.Type
    ) -> T? {
        performSetRoot(destination, animation: animation)?.coordinatable as? T
    }
}

@MainActor
extension RootCoordinatable {
    /// Swaps the root branch. Returns `nil` when the route is unavailable on
    /// this OS, leaving the current root in place.
    func performSetRoot(_ destination: Destinations, animation: Animation?) -> Destination? {
        guard destination.isAvailable else { return nil }
        root.setup(for: self)
        return root.setRoot(root: destination.resolvedValue(for: self), animation: animation)
    }
}

/// The view that renders a ``RootCoordinatable`` and its modals.
///
/// Get it from ``Coordinatable/view``; don't create it directly.
public struct RootCoordinatableView: CoordinatableView {
    private let _coordinator: any RootCoordinatable

    public var coordinator: any Coordinatable {
        _coordinator
    }

    init(coordinator: any RootCoordinatable) {
        self._coordinator = coordinator
    }

    @ViewBuilder
    func coordinatableView() -> some View {
        if let root = _coordinator._resolvedRoot.root {
            wrappedView(root)
                .environmentCoordinatable(coordinator)
                .id(_coordinator._resolvedRoot.root?.id)
        } else {
            EmptyView()
        }
    }

    public var body: some View {
        coordinator.customize(
            AnyView(
                coordinatableView()
            )
        )
        .applyContainerModals(
            destinations: _coordinator._resolvedRoot.modals,
            onDismissSheet: { id in (_coordinator as any Coordinatable).removeContainerModal(id: id, type: .sheet) },
            onDismissFullScreenCover: { id in (_coordinator as any Coordinatable).removeContainerModal(id: id, type: .fullScreenCover) },
            modalContent: wrappedView
        )
        .environmentCoordinatable(coordinator)
    }
}

@MainActor
extension RootCoordinatable {
    var _root: any _MutableRoot { root }
    var _resolvedRoot: any _MutableRoot {
        root.setup(for: self)
        return root
    }
}

@MainActor
public extension RootCoordinatable {
    /// Sets the default animation for this coordinator's navigation changes. Pass `nil` to disable it.
    ///
    /// Applies to root swaps and modal presentations.
    func setTransitionAnimation(_ animation: Animation?) { root.animation = animation }
}
