//
//  Destination.swift
//  Scaffolding
//
//  Created by Alexandr Valíček on 22.09.2025.
//

import SwiftUI

/// A route case without its associated values.
///
/// ``Scaffoldable(codable:)`` generates a conforming
/// `Destinations.Meta` enum. Pass its cases to queries and case-based
/// navigation such as ``FlowCoordinatable/isInStack(_:)``,
/// ``FlowCoordinatable/popToFirst(_:)``, and
/// ``TabCoordinatable/selectFirstTab(_:)``. `.detail(id: 1)` and
/// `.detail(id: 2)` share the meta case `.detail`.
@MainActor
public protocol DestinationMeta: Equatable { }

/// How a destination is shown: as a root, pushed, or presented.
///
/// ``Destination/routeType`` and ``Coordinatable/routeType`` report how a
/// screen or coordinator entered its owner. ``Destination/presentationType``
/// reports how a screen appears, including a presentation it inherits.
public enum DestinationType: Sendable {
    /// A structural destination: its owner's root, a tab, or a split column.
    case root
    /// Pushed onto a navigation stack.
    case push
    /// Presented as a sheet.
    case sheet
    /// Presented as a full-screen cover. On macOS it renders as a sheet.
    case fullScreenCover

    /// Whether this is `.sheet` or `.fullScreenCover`.
    public var isModal: Bool {
        switch self {
        case .sheet, .fullScreenCover:
            return true
        default: return false
        }
    }

    static func from(presentationType: PresentationType) -> DestinationType {
        return switch presentationType {
        case .push:
                .push
        case .sheet:
                .sheet
        case .fullScreenCover:
                .fullScreenCover
        }
    }
}

/// How the framework attaches a destination: pushed or presented.
///
/// You don't pass this at call sites. Push with
/// ``FlowCoordinatable/route(to:policy:)``; present with
/// ``Coordinatable/present(_:as:policy:)`` and a ``ModalPresentationType``.
public enum PresentationType: Sendable {
    /// Pushed onto a navigation stack.
    case push
    /// Presented as a sheet.
    case sheet
    /// Presented as a full-screen cover.
    case fullScreenCover
}

/// Whether a navigation request applies when its case is already showing.
///
/// Use `.distinct` to absorb double taps. It compares cases only:
/// `.detail(id: 1)` matches `.detail(id: 2)`. Guard record identity with
/// your own state. See <doc:Essentials#Know-the-surprising-semantics>.
public enum RoutePolicy: Sendable {
    /// Apply every request. The default; use it when repeating a case is
    /// intentional, such as nested folders.
    case always
    /// Skip the request when its case already occupies the target: the top
    /// of the stack for a push, an existing request (visible or queued) for a
    /// presentation, or the column for a split setter.
    case distinct
}

/// The modal style for ``Coordinatable/present(_:as:policy:)``: a sheet or a
/// full-screen cover.
///
/// ```swift
/// coordinator.present(.player, as: .fullScreenCover)
/// ```
///
/// Configure sizing and dismissal with SwiftUI modifiers on the presented
/// content; see <doc:ModalsAndResults#Configure-presented-content>. To push,
/// use ``FlowCoordinatable/route(to:policy:)``.
///
/// ## Topics
///
/// ### Presentation Styles
///
/// - ``sheet``
/// - ``fullScreenCover``
public enum ModalPresentationType: Equatable, Sendable {
    /// A sheet. The default for `present`.
    case sheet

    /// A full-screen cover. On macOS it renders as a sheet but still reports
    /// `.fullScreenCover`.
    case fullScreenCover

    var presentationType: PresentationType {
        switch self {
        case .sheet: return .sheet
        case .fullScreenCover: return .fullScreenCover
        }
    }
}

// MARK: - Environment Key

private struct DestinationEnvironmentKey: @MainActor EnvironmentKey {
    @MainActor static let defaultValue: Destination = .dummy
}

public extension EnvironmentValues {
    /// The destination this view renders, injected by Scaffolding.
    ///
    /// ```swift
    /// @Environment(\.destination) private var destination
    /// ```
    ///
    /// Call ``Destination/dismiss()`` or ``Destination/dismiss(returning:)`` to
    /// close the screen. Read ``Destination/presentationType``,
    /// ``Destination/meta``, or ``Destination/column`` to adapt it. Outside a
    /// coordinator, such as a view previewed alone, this is a placeholder that
    /// reads `.root` and whose `dismiss()` does nothing. See
    /// <doc:Essentials#Use-the-destination-value>.
    @MainActor
    var destination: Destination {
        get { self[DestinationEnvironmentKey.self] }
        set { self[DestinationEnvironmentKey.self] = newValue }
    }
}

/// A route resolved into a screen or child coordinator, with its routing
/// metadata.
///
/// Views read their destination with `@Environment(\.destination)` to close
/// themselves or adapt their chrome:
///
/// ```swift
/// struct CloseButton: View {
///     @Environment(\.destination) private var destination
///
///     var body: some View {
///         if destination.presentationType.isModal {
///             Button("Close") { destination.dismiss() }
///         }
///     }
/// }
/// ```
///
/// The generated `Destinations` enum creates destinations through
/// ``Destinationable/value(for:)``; you don't create them yourself.
///
/// ## Topics
///
/// ### Closing the Screen
///
/// - ``dismiss()``
/// - ``dismiss(returning:)``
///
/// ### Reading Where the Screen Is
///
/// - ``presentationType``
/// - ``routeType``
/// - ``meta``
/// - ``column``
///
/// ### Tab Metadata
///
/// - ``badge``
/// - ``accessibilityIdentifier``
@MainActor
public struct Destination: Identifiable {
    /// Mutable state shared by every value-copy of a destination.
    ///
    /// Holds the awaited result and a single-shot guard, so dismissal
    /// resolves exactly once even if the destination is removed through
    /// multiple paths (e.g. user-swipe + programmatic `pop`).
    @MainActor
    final class ResolutionState {
        var didResolve: Bool = false

        /// A value handed back by `dismiss(returning:)` or
        /// `dismissCoordinator(returning:)`, consumed by the `awaiting:` APIs.
        var result: Any?

        private var continuations: [UUID: CheckedContinuation<Void, Never>] = [:]

        /// Captures only this destination's lifetime, so callers can configure
        /// the child before waiting without starting an unstructured task.
        func resultWaiter<Result>(for resultType: Result.Type) -> @MainActor () async -> Result? {
            { [self] in
                await awaitResolution()
                return Task.isCancelled ? nil : result as? Result
            }
        }

        func resolve() {
            guard !didResolve else { return }
            didResolve = true
            let pending = continuations
            continuations = [:]
            for continuation in pending.values {
                continuation.resume()
            }
        }

        /// Cancellation releases this waiter without dismissing shared UI.
        func awaitResolution() async {
            guard !didResolve, !Task.isCancelled else { return }
            let id = UUID()
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    guard !didResolve, !Task.isCancelled else {
                        continuation.resume()
                        return
                    }
                    continuations[id] = continuation
                }
            } onCancel: {
                Task { @MainActor in
                    self.continuations.removeValue(forKey: id)?.resume()
                }
            }
        }

    }

    /// This destination instance's identity. Two destinations for the same
    /// case have different IDs.
    public internal(set) var id: UUID = .init()

    private var _resolution = ResolutionState()
    var resolution: ResolutionState { _resolution }

    private var _view: AnyView?
    private var _tabItem: AnyView?
    /// The child coordinator a coordinator route built, or `nil` for a view
    /// route. Created with the destination, so it exists for as long as the
    /// destination does.
    private(set) var coordinatable: (any Coordinatable)?

    var tabRole: TabRole?

    var pushType: PresentationType?

    /// The original `Destinations` enum value this destination was resolved
    /// from, when known. Used for navigation-state capture.
    var source: Any?

    /// The badge on this destination's tab item, or `nil`.
    ///
    /// Set it with `setBadge(_:for:)` on the tab coordinator.
    public internal(set) var badge: String?

    /// The accessibility identifier on this destination's tab item, or `nil`.
    ///
    /// Set it with ``TabCoordinatable/setTabAccessibilityIdentifier(_:for:)``.
    public internal(set) var accessibilityIdentifier: String?

    /// How this destination entered its own coordinator.
    ///
    /// `.root` for a coordinator's root, a tab, or a split column; otherwise
    /// `.push`, `.sheet`, or `.fullScreenCover`. A flow's root reads `.root`
    /// even when the flow is presented; use ``presentationType`` for chrome.
    public internal(set) var routeType: DestinationType = .root

    /// The split column this destination occupies, or `nil`.
    ///
    /// Only destinations a ``SplitCoordinatable`` owns directly have a column.
    /// Screens inside a child flow hosted in a column read `nil`.
    public internal(set) var column: SplitColumn?

    /// How this screen appears: `.root`, `.push`, `.sheet`, or
    /// `.fullScreenCover`.
    ///
    /// Roots, tabs, and columns inherit their host's presentation: the root of
    /// a flow presented as a sheet reads `.sheet`, and the root of a pushed
    /// child flow reads `.push`. They read `.root` only when nothing above them
    /// was pushed or presented. Use this, not ``routeType``, to choose Back or
    /// Close.
    public var presentationType: DestinationType {
        switch pushType {
        case .push:
                .push
        case .sheet:
                .sheet
        case .fullScreenCover:
                .fullScreenCover
        case nil:
                .root
        }
    }

    /// The route case this destination was built from, without its associated
    /// values.
    ///
    /// Cast it to the owner's meta type to compare:
    /// `(destination.meta as? HomeCoordinator.Destinations.Meta) == .detail`.
    public let meta: any DestinationMeta
    weak var parent: (any Coordinatable)?

    // MARK: - Environment-Injected Accessors

    /// Returns the view with Destination injected into environment
    var view: AnyView? {
        guard let v = _view else { return nil }
        return AnyView(v.environment(\.destination, self))
    }

    /// Returns the tab item view with Destination injected into environment
    var tabItem: AnyView? {
        guard parent != nil, let item = _tabItem else { return nil }
        return AnyView(item.environment(\.destination, self))
    }

    // MARK: - Basic Initializers

    /// Creates a destination that shows `value`. Generated code calls this.
    public init<V: View>(
        _ value: V,
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        self._view = AnyView(value)
        self.meta = meta
        self.parent = parent
    }

    /// Creates a destination backed by a child coordinator. Generated code
    /// calls this.
    public init(
        _ factory: @escaping () -> any Coordinatable,
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        self.coordinatable = factory()
        self.meta = meta
        self.parent = parent
    }

    /// Creates a tab destination backed by a child coordinator, with a tab
    /// label. Generated code calls this.
    public init<V: View>(
        _ factory: @escaping () -> (any Coordinatable, V),
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        let (coordinator, label) = factory()

        self.coordinatable = coordinator
        self._tabItem = AnyView(label)
        self.meta = meta
        self.parent = parent
    }

    /// Creates a tab destination with content and a tab label. Generated code
    /// calls this.
    public init<V: View, T: View>(
        _ factory: @escaping () -> (V, T),
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        let (v, t) = factory()

        self._view = AnyView(v)
        self.meta = meta
        self.parent = parent
        self._tabItem = AnyView(t)
    }

    // MARK: - TabRole Initializers

    /// Creates a tab destination with content and a tab role. Generated code
    /// calls this.
    public init<V: View>(
        _ factory: @escaping () -> (V, TabRole),
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        let (v, role) = factory()

        self._view = AnyView(v)
        self.meta = meta
        self.parent = parent
        self.tabRole = role
    }

    /// Creates a tab destination backed by a child coordinator, with a tab
    /// role. Generated code calls this.
    public init(
        _ factory: @escaping () -> (any Coordinatable, TabRole),
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        let (coordinator, role) = factory()

        self.coordinatable = coordinator
        self.meta = meta
        self.parent = parent
        self.tabRole = role
    }

    /// Creates a tab destination with content, a tab label, and a tab role.
    /// Generated code calls this.
    public init<V: View, T: View>(
        _ factory: @escaping () -> (V, T, TabRole),
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        let (v, t, role) = factory()

        self._view = AnyView(v)
        self.meta = meta
        self.parent = parent
        self._tabItem = AnyView(t)
        self.tabRole = role
    }

    /// Creates a tab destination backed by a child coordinator, with a tab
    /// label and a tab role. Generated code calls this.
    public init<V: View>(
        _ factory: @escaping () -> (any Coordinatable, V, TabRole),
        meta: any DestinationMeta,
        parent: any Coordinatable
    ) {
        let (coordinator, label, role) = factory()

        self.coordinatable = coordinator
        self._tabItem = AnyView(label)
        self.meta = meta
        self.parent = parent
        self.tabRole = role
    }

    // MARK: - Mutating Methods

    /// Structural content survives removal of its coordinator. Give a reused
    /// coordinator a fresh dismissal lifetime; retained old copies stay inert.
    mutating func renewDismissalIfResolved() {
        if _resolution.didResolve {
            _resolution = ResolutionState()
        }
    }

    /// Whether this destination was built from the given route case.
    /// Another coordinator's case never matches.
    func matches<Meta: DestinationMeta>(_ meta: Meta) -> Bool {
        (self.meta as? Meta) == meta
    }

    // MARK: - Resolution

    /// Resolves the destination's awaiting callers exactly once.
    /// Called from every removal site: pop, popToRoot, popToFirst/Last,
    /// setRoot, dismissCoordinator, removeModalDestination, sheet swipe.
    func resolveDismissal() {
        resolveDismissals([self])
    }
}

@MainActor
extension Destination: @MainActor Equatable, @MainActor Hashable {
    public static func ==(lhs: Destination, rhs: Destination) -> Bool {
        return lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
