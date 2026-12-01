import SwiftUI

/// Generates the `Destinations` enum for a coordinator class.
///
/// Attach it to a class conforming to ``FlowCoordinatable``,
/// ``TabCoordinatable``, ``RootCoordinatable``, or ``SplitCoordinatable``.
/// Each class-body function marked ``Route()`` becomes a case, and its
/// parameters become associated values. Functions in extensions are never
/// scanned.
///
/// ```swift
/// @MainActor @Observable @Scaffoldable
/// final class HomeCoordinator: @MainActor FlowCoordinatable {
///     var stack = FlowStack<HomeCoordinator>(root: .home)
///
///     @Route func home() -> some View { HomeView() }
///     @Route func detail(id: Int) -> some View { DetailView(id: id) }
///     @Route func settings() -> SettingsCoordinator { SettingsCoordinator() }
/// }
///
/// coordinator.route(to: .detail(id: 42))
/// ```
///
/// `codable` (default `false`) makes `Destinations` `Codable` for
/// <doc:StateRestoration>. Every route parameter must then be `Codable`.
///
/// The option takes a literal `true` or `false`. See <doc:DefiningRoutes>.
@attached(member, names: named(Destinations), named(__ScaffoldingRouteTypes), named(ChildRoute), named(ChildRouteMeta), named(route), named(present), named(setRoot), named(popToFirst), named(popToLast), named(selectFirstTab), named(selectLastTab), named(appendTab), named(insertTab), named(setSidebar), named(setContent), named(setDetail))
public macro Scaffoldable(codable: Bool = false) = #externalMacro(module: "ScaffoldingMacros", type: "ScaffoldableMacro")

/// Marks a class-body function of a `@Scaffoldable` coordinator as a route.
///
/// Every route needs it; nothing is inferred from a return type alone, so
/// helpers such as `customize(_:)` or a shared view builder need no marking.
/// The return type says what the route is:
///
/// ```swift
/// @Route func home() -> some View { HomeView() }                        // a screen
/// @Route func settings() -> SettingsCoordinator { SettingsCoordinator() } // a typed child
/// @Route func help() -> any Coordinatable { HelpCoordinator() }          // an untyped child
/// ```
///
/// Navigating to a typed child returns that coordinator's type, or `nil` when
/// the request is skipped. A screen or an untyped child returns `Self`:
///
/// ```swift
/// route(to: .settings)?.route(to: .account)   // SettingsCoordinator?
/// ```
///
/// A tab adds its label, its role, or both in a tuple, with the content first:
///
/// ```swift
/// @Route func home() -> (HomeCoordinator, some View) {
///     (HomeCoordinator(), Label("Home", systemImage: "house"))
/// }
///
/// selectFirstTab(.home)?.popToRoot()          // HomeCoordinator?
/// ```
///
/// Routes inside `#if` or marked `@available` keep the untyped call, as do
/// calls that rely on a default argument. A function in an extension cannot
/// be a route: a member macro sees only the class body.
@attached(peer)
public macro Route() = #externalMacro(module: "ScaffoldingMacros", type: "RouteMacro")

/// The animation type the generated typed `setRoot` overloads name, so a
/// coordinator file doesn't have to import SwiftUI for them.
public typealias _NavigationAnimation = SwiftUI.Animation
