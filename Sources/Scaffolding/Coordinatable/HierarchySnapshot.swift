//
//  HierarchySnapshot.swift
//  Scaffolding
//

import SwiftUI

/// The role a destination plays in the coordinator that owns it.
public enum HierarchyRole: Equatable, Sendable {
    /// The coordinator's root destination.
    case root
    /// A screen or child pushed onto a flow.
    case push
    /// A modal presented as a sheet.
    case sheet
    /// A modal presented as a full-screen cover.
    case fullScreenCover
    /// The tab at `index`; `isSelected` marks the selected tab.
    case tab(index: Int, isSelected: Bool)
    /// A split-view column.
    case column(SplitColumn)

    /// Whether the role is `.sheet` or `.fullScreenCover`.
    public var isModal: Bool {
        self == .sheet || self == .fullScreenCover
    }

    /// Whether the role is a tab.
    public var isTab: Bool {
        if case .tab = self { return true }
        return false
    }

    /// Whether the role is a split-view column.
    public var isColumn: Bool {
        if case .column = self { return true }
        return false
    }
}

/// One destination in a snapshot of the coordinator tree.
///
/// Taking a snapshot never creates coordinators or runs route factories.
@MainActor
public struct HierarchyNode {
    /// How the owner displays this destination.
    public let role: HierarchyRole

    /// The destination's route case, without its payload.
    public let meta: any DestinationMeta

    /// The child coordinator, or `nil` for a view route.
    public let coordinator: (any Coordinatable)?

    /// Whether the route builds a child coordinator: `coordinator != nil`.
    public let hasCoordinator: Bool

    /// The child coordinator's destinations, recursively. Empty for a view route.
    public let children: [HierarchyNode]

    /// The case as ``Coordinatable/debugHierarchy()`` prints it, such as `.detail`.
    public var metaDescription: String {
        ".\(String(describing: meta))"
    }
}

@MainActor
public extension Coordinatable {
    /// Returns this coordinator's destinations as a tree of ``HierarchyNode`` values.
    ///
    /// This is the structured form of ``debugHierarchy()``, for tests and
    /// debug UIs:
    ///
    /// ```swift
    /// let pushed = coordinator.hierarchySnapshot().filter { $0.role == .push }
    /// ```
    ///
    /// The root, tabs, or columns come first, then pushes and modals in order.
    /// Taking a snapshot runs no route factories and creates no coordinators.
    /// A container that has not resolved its initial destinations returns an
    /// empty array; in tests, call `activated()` first. See <doc:Orientation>.
    func hierarchySnapshot() -> [HierarchyNode] {
        guard let storage = _storage else { return [] }
        return storage.structure.map { _node(for: $0.destination, role: $0.role) }
            + storage.entries.map { _node(for: $0, role: .init($0.pushType)) }
    }
}

@MainActor
extension Coordinatable {
    /// Label used by ``debugHierarchy()`` for this coordinator's kind.
    var _kindLabel: String { _storage?.kindLabel ?? "coordinator" }

    private func _node(for destination: Destination, role: HierarchyRole) -> HierarchyNode {
        let child = destination.coordinatable
        return HierarchyNode(
            role: role,
            meta: destination.meta,
            coordinator: child,
            hasCoordinator: child != nil,
            children: child?.hierarchySnapshot() ?? []
        )
    }
}

extension HierarchyRole {
    init(_ pushType: PresentationType?) {
        switch pushType {
        case .push: self = .push
        case .sheet: self = .sheet
        case .fullScreenCover: self = .fullScreenCover
        case nil: self = .root
        }
    }

    /// The role's label in ``Coordinatable/debugHierarchy()`` output.
    var debugLabel: String {
        switch self {
        case .root: return "root"
        case .push: return "push"
        case .sheet: return "sheet"
        case .fullScreenCover: return "fullScreenCover"
        case .tab(let index, let isSelected): return "tab[\(index)]\(isSelected ? "*" : "")"
        case .column(let column): return column.rawValue
        }
    }
}
