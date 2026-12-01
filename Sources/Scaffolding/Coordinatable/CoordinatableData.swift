//
//  CoordinatableData.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 26.09.2025.
//

import SwiftUI

/// The shared interface of the coordinator state containers.
///
/// ``FlowStack``, ``Root``, ``TabItems``, and ``SplitColumns`` conform. Read a
/// container's state freely; change it only through coordinator methods.
@MainActor
public protocol CoordinatableData: Identifiable {
    /// The coordinator that owns this container.
    associatedtype Coordinator: Coordinatable

    /// The host of the owning coordinator, or `nil` at the top level.
    var parent: (any Coordinatable)? { get }

    /// Whether the owning coordinator renders inside a `NavigationStack`
    /// owned by an ancestor flow.
    var hasLayerNavigationCoordinator: Bool { get }
}

/// What the framework needs from any container, whatever its kind.
///
/// Code that handles all four coordinator kinds reads this through
/// `Coordinatable._storage` instead of casting to each protocol in turn.
@MainActor
protocol _MutableCoordinatableData: AnyObject, CoordinatableData {
    var parent: (any Coordinatable)? { get set }
    var hasLayerNavigationCoordinator: Bool { get set }
    var animation: Animation? { get set }
    var presentedAs: PresentationType? { get set }

    /// Whether the initial destinations have been resolved.
    var isSetup: Bool { get }

    /// Resolves the initial destinations once; later calls do nothing.
    func setup(for coordinator: Coordinator)

    /// `"flow"`, `"root"`, `"tab"`, or `"split"`.
    var kindLabel: String { get }

    /// The destinations that live as long as the container: its root, tabs,
    /// or columns, with the role each plays.
    var structure: [(role: HierarchyRole, destination: Destination)] { get }

    /// Rewrites each structural destination in place.
    func updateStructure(_ transform: (Destination) -> Destination)

    /// Whether structural children share a navigation stack, given whether
    /// the container itself does. A flow always provides one; split columns
    /// never do.
    func structuralNavigationLayer(inherited: Bool) -> Bool

    /// Whether dismissing a structural child dismisses the owner. True for a
    /// flow's or root coordinator's root; tabs and columns stay put.
    var structuralChildDismissesOwner: Bool { get }

    /// The structural destination that continues an enclosing navigation
    /// stack through this container: a root coordinator's root or the
    /// selected tab. `nil` for a flow, which is handled as the stack's own
    /// level, and for a split, whose columns start new stacks.
    var forwardedDestination: Destination? { get }

    /// Everything above the structure: pushes and modal requests for a flow,
    /// modal requests otherwise. Bottom first.
    var entries: [Destination] { get set }
}

@MainActor
extension _MutableCoordinatableData {
    /// Type-erased ``setup(for:)`` for code that only has `any Coordinatable`.
    func resolve(for coordinator: any Coordinatable) {
        guard !isSetup, let coordinator = coordinator as? Coordinator else { return }
        setup(for: coordinator)
    }

    var structuralDestinations: [Destination] { structure.map(\.destination) }

    /// The modal requests this coordinator owns, visible and queued.
    var ownModals: [Destination] { entries.filter { $0.routeType.isModal } }

    /// Removes the entry at `index` and everything above it, as a pop to
    /// below that entry does.
    func removeEntries(from index: Int) {
        let removed = Array(entries[index...])
        withScaffoldingAnimation(animation) { entries.removeSubrange(index...) }
        resolveDismissals(removed)
    }
}

@MainActor
extension Coordinatable {
    /// The container behind this coordinator, without resolving its initial
    /// destinations. `nil` for a type that adopts `Coordinatable` directly.
    ///
    /// This is the one place that knows the four coordinator kinds apart.
    var _storage: (any _MutableCoordinatableData)? {
        if let flow = self as? any FlowCoordinatable { return flow._stack }
        if let root = self as? any RootCoordinatable { return root._root }
        if let tabs = self as? any TabCoordinatable { return tabs._tabItems }
        if let split = self as? any SplitCoordinatable { return split._columns }
        return nil
    }

    /// The container behind this coordinator, with its initial destinations
    /// resolved.
    var _resolvedStorage: (any _MutableCoordinatableData)? {
        let storage = _storage
        storage?.resolve(for: self)
        return storage
    }
}
