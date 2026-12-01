//
//  FlowStack.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 26.09.2025.
//

import SwiftUI
import Observation

/// A type-erased, read-only view of a ``FlowStack``.
///
/// Change navigation through the owning coordinator's methods.
@MainActor
public protocol AnyFlowStack: AnyObject, CoordinatableData where Coordinator: FlowCoordinatable {
    /// The flow's root destination.
    var root: Destination? { get }
    /// The pushed and presented entries above the root, bottom first.
    var destinations: [Destination] { get }
    /// The default animation for this flow's navigation changes.
    var animation: Animation? { get }
    /// The presentation this flow inherits from its host: `.push`, `.sheet`,
    /// or `.fullScreenCover`, or `nil` when no host pushes or presents it.
    var presentedAs: PresentationType? { get }
}

/// The observable navigation state of a ``FlowCoordinatable``.
///
/// Holds the root and the pushed and presented entries above it. Seed it with
/// an initializer; change it through the coordinator's methods.
///
/// ```swift
/// var stack = FlowStack<HomeCoordinator>(root: .home)
/// ```
@MainActor
@Observable
public class FlowStack<Coordinator: FlowCoordinatable>: AnyFlowStack {
    /// The destination at the bottom of the stack.
    public internal(set) var root: Destination?
    /// The coordinator hosting this flow, or `nil` at the top level.
    public internal(set) weak var parent: (any Coordinatable)?
    /// Whether this flow renders in an enclosing flow's `NavigationStack`
    /// instead of its own, as when it is pushed.
    public internal(set) var hasLayerNavigationCoordinator: Bool = false
    /// The default animation for root changes, pushes, pops, and modal changes.
    public internal(set) var animation: Animation? = .default
    /// The presentation this flow inherits from its host: `.push`, `.sheet`,
    /// or `.fullScreenCover`, or `nil` when no host pushes or presents it.
    public internal(set) var presentedAs: PresentationType?

    /// The pushed and presented entries above the root, bottom first.
    public internal(set) var destinations: [Destination] = .init()

    private(set) var isSetup: Bool = false
    private var initialRoot: Coordinator.Destinations?
    private var initialPath: [Coordinator.Destinations] = []
    private weak var coordinator: Coordinator?

    /// Creates a stack that shows a root.
    ///
    /// A root unavailable on the current OS leaves the flow empty and logs a
    /// fault.
    ///
    /// - Parameter root: The root case.
    public init(root: Coordinator.Destinations) {
        self.initialRoot = root
    }

    /// Creates a stack with a root and screens already pushed above it.
    ///
    /// Use it to seed a preview, a test, or a deep entry point. The path is
    /// built on first use. Pushes unavailable on the current OS are skipped.
    /// An unavailable root leaves the flow empty and logs a fault; check
    /// `isAvailable` when a root carries an `@available` route.
    ///
    /// ```swift
    /// var stack = FlowStack<HomeCoordinator>(root: .home, pushing: [.detail(id: 42)])
    /// ```
    ///
    /// - Parameters:
    ///   - root: The root case.
    ///   - path: Cases to push above the root, bottom first.
    public init(root: Coordinator.Destinations, pushing path: [Coordinator.Destinations]) {
        self.initialRoot = root
        self.initialPath = path
    }

    func setup(for coordinator: Coordinator) {
        guard !isSetup else { return }
        isSetup = true
        self.coordinator = coordinator
        if let rootDestination = initialRoot, root == nil, _isAvailableInitially(rootDestination, as: "flow root") {
            var rootDest = rootDestination.resolvedValue(for: coordinator)

            _warnIfSplitInsideNavigationStack(rootDest.coordinatable)
            rootDest.coordinatable?.attach(to: coordinator, navigationLayer: true, presentation: presentedAs)

            if let presentedAs {
                rootDest.pushType = presentedAs
            }

            root = rootDest
        }
        initialRoot = nil
        if !initialPath.isEmpty {
            for element in initialPath where element.isAvailable {
                var dest = element.resolvedValue(for: coordinator)

                _warnIfSplitInsideNavigationStack(dest.coordinatable)
                dest.pushType = .push
                dest.routeType = .push
                dest.coordinatable?.attach(to: coordinator, navigationLayer: true, presentation: .push)

                destinations.append(dest)
            }
            initialPath = []
        }
    }

}

@MainActor
extension FlowStack {
    func push(destination: Destination) {
        // A path change with no transaction is applied without animation by
        // NavigationStack on macOS, so the push snapped there while iOS
        // animated it either way. Carrying the stack's animation makes the
        // same call behave the same on both.
        withScaffoldingAnimation(animation) {
            destinations.append(destination)
        }
    }

    func pop() {
        guard !destinations.isEmpty else {
            coordinator?.dismissCoordinator()
            return
        }
        let removed = withScaffoldingAnimation(animation) { destinations.removeLast() }
        removed.resolveDismissal()
    }

    func pop(count: Int) {
        let removeCount = min(max(count, 0), destinations.count)
        guard removeCount > 0 else { return }
        let removed = Array(destinations.suffix(removeCount))
        withScaffoldingAnimation(animation) {
            destinations.removeLast(removeCount)
        }
        resolveDismissals(removed)
    }

    func popToRoot() {
        let removed = destinations
        withScaffoldingAnimation(animation) {
            destinations.removeAll()
        }
        resolveDismissals(removed)
    }

    func popToFirst(_ meta: Coordinator.Destinations.Meta) -> Destination? {
        if let root, root.matches(meta) {
            popToRoot()
            return root
        }
        return pop(toIndex: destinations.firstIndex { $0.matches(meta) })
    }

    func popToLast(_ meta: Coordinator.Destinations.Meta) -> Destination? {
        if let index = destinations.lastIndex(where: { $0.matches(meta) }) {
            return pop(toIndex: index)
        }
        guard let root, root.matches(meta) else { return nil }
        popToRoot()
        return root
    }

    /// Removes everything above the entry at `index` and returns that entry.
    private func pop(toIndex index: Int?) -> Destination? {
        guard let index else { return nil }
        let target = destinations[index]
        pop(count: destinations.count - index - 1)
        return target
    }

    @discardableResult
    func setRoot(root: Destination, animation: Animation?) -> Destination {
        let removed = [self.root].compactMap { $0 } + destinations
        var root = root
        withScaffoldingAnimation(animation ?? self.animation) {
            destinations.removeAll()
            _warnIfSplitInsideNavigationStack(root.coordinatable)
            if let coordinator {
                root.coordinatable?.attach(to: coordinator, navigationLayer: true, presentation: presentedAs)
            }
            if root.pushType == nil { root.pushType = presentedAs }
            self.root = root
        }
        resolveDismissals(removed)
        return root
    }
}

@MainActor
protocol _MutableFlowStack: AnyFlowStack, _MutableCoordinatableData {
    var root: Destination? { get set }
    var destinations: [Destination] { get set }
}

extension FlowStack: _MutableFlowStack {
    var kindLabel: String { "flow" }

    var structure: [(role: HierarchyRole, destination: Destination)] {
        root.map { [(.root, $0)] } ?? []
    }

    func updateStructure(_ transform: (Destination) -> Destination) {
        root = root.map(transform)
    }

    // A flow provides the navigation layer to its structural root whether it
    // owns the native stack or shares an ancestor's.
    func structuralNavigationLayer(inherited: Bool) -> Bool { true }

    var structuralChildDismissesOwner: Bool { true }

    var forwardedDestination: Destination? { nil }

    var entries: [Destination] {
        get { destinations }
        set { destinations = newValue }
    }
}
