# Defining Routes

Mark route functions, use the generated cases, and fix signatures the
macro rejects.

## Overview

`@Scaffoldable` reads the class body and generates a `Destinations` enum with
one case per function marked ``Route()``. Parameters become associated values; labels and
default values carry over. A nested `Destinations.Meta` enum names each case
without its payload.

Write `///` or `/** ... */` documentation on the route function. The macro
copies it to the generated case and default-argument convenience factories.
Undocumented routes get no synthesized documentation; implementation bodies
and ordinary comments are omitted.

```swift
@Observable @Scaffoldable
final class HomeCoordinator: FlowCoordinatable {
    var stack = FlowStack<HomeCoordinator>(root: .home)

    @Route func home() -> some View { HomeView() }                         // .home
    @Route func detail(id: Int, editable: Bool = false) -> some View {     // .detail(id:editable:)
        DetailView(id: id, editable: editable)
    }
    @Route func settings() -> SettingsCoordinator { .init() }              // .settings
}

// At a call site
coordinator.route(to: .detail(id: 42))
```

The coordinator protocols are isolated to the main actor, so a class that
conforms in its declaration is isolated too, along with its extensions. It
needs no `@MainActor`, whatever the module's default isolation. A conformance
added in an extension does not isolate the class.

## Mark every route

A function is a route only when it carries `@Route`. Its return type decides
what the route is:

| Return type | Destination | Coordinator |
|---|---|---|
| `some View` | Screen | Any |
| A concrete coordinator, such as `SettingsCoordinator` | Child coordinator | Any |
| `(Child, some View)` | Child + tab label | ``TabCoordinatable`` |
| `(some View, some View)` | Screen + tab label | ``TabCoordinatable`` |
| `(Child, TabRole)`, `(some View, TabRole)` | Content + tab role | ``TabCoordinatable`` |
| `(Child, some View, TabRole)`, `(some View, some View, TabRole)` | Content + label + role | ``TabCoordinatable`` |

`Child` is a concrete coordinator type.

- Nothing is inferred from a return type. An unmarked function is never a
  route, so `customize(_:)`, view builders, and coordinator factories need no
  annotation wherever they live.
- `@Route` on any other return type is an error. That includes
  `any Coordinatable`, alone or as a tab tuple's child: name the coordinator
  the route builds.
- A coordinator with no `@Route` that has a function returning `some View`,
  `any Coordinatable`, or a tab tuple of those is an error that points at the
  missing attribute. Unmarked functions returning a concrete coordinator are
  not detected.
- **A route must be in the class body.** A member macro cannot see extensions,
  so `@Route` there generates no case.

On a non-tab coordinator, tab tuples compile with a warning and their label
and role are ignored.

## Return the child a route builds

A child route returns its concrete coordinator. Navigating to the route
returns that coordinator's type:

```swift
@Route func settings() -> SettingsCoordinator { .init() }

// At a call site
route(to: .settings)?.route(to: .account)   // SettingsCoordinator?
```

- Every call that reaches a child has the typed form: `route`, `present`,
  `setRoot`, `popToFirst`, `popToLast`, `selectFirstTab`, `selectLastTab`,
  `appendTab`, `insertTab`, `setDetail`, `setContent`, and `setSidebar`.
- The call returns `nil` when the request is skipped. A view route still
  navigates but returns `Self`.
- A tab names its child first in the tuple:
  `@Route func home() -> (HomeCoordinator, some View)`.
- Routes inside `#if` or marked `@available` keep the untyped call and return
  `Self`, as do calls that rely on a default argument.
- The typed call is as visible as its route function. In a `public`
  coordinator, mark a route `public` to chain into it from another module; a
  route left internal may build an internal coordinator.

One route builds one coordinator type. When the child varies, such as a tab
shell on iPhone and a split shell on iPad, declare one route per coordinator
and choose the route at the call site:

```swift
@Route func tabs() -> MainTabCoordinator { .init() }
@Route func split() -> MainSplitCoordinator { .init() }

func showShell() {
    switch layout {
    case .tabs: setRoot(.tabs)
    case .split: setRoot(.split)
    }
}
```

## Set the macro option

| Option | Default | Effect |
|---|---|---|
| `codable` | `false` | Makes `Destinations` `Codable` for <doc:StateRestoration>. Every route parameter must be `Codable`. |

## Use access, conditions, and availability

- Generated code keeps the coordinator's `public` or `package` access.
- Routes inside class-body `#if` blocks keep their conditions, including
  nesting. Mutually exclusive branches may reuse a route name.
- `@available(iOS 27, macOS 27, *)` guards the factory at runtime. Navigation
  methods, restoration, seeded flow pushes, and seeded tabs skip unavailable
  routes. An unavailable initial root or split column stays empty and logs a
  fault; check `Destinations.isAvailable` before choosing one.
- Parameterless cases also carry the availability annotation. Swift forbids
  that annotation on cases with associated values, so payload-bearing cases
  remain constructible. Their payload types must be available at the
  coordinator's deployment floor; the factory still runs only on supported OSes.
- Default arguments use generated main-actor convenience factories. Calls such
  as `.detail()` can read coordinator static state without changing the stored
  payload or its Codable representation. Defaults are evaluated at the call;
  source-location defaults such as `#fileID` and `#line` retain the caller's location,
  including on `@autoclosure` parameters.
- Closure typealiases declared in the class body (including `#if` branches) and
  parenthesized function types work in default-argument factories. An alias may
  be a closure in one branch and a value in another. For a closure alias declared
  elsewhere, write `@escaping` explicitly when the route has default arguments
  or returns a concrete coordinator;
  the macro cannot resolve aliases outside the class body.
- Payload types named `Meta` or `Owner` retain their original meaning; the
  generated enum's types do not shadow them.
- A top-level `sending` annotation stays on the route factory, but is removed
  from the enum's stored payload type. Swift checks the transfer at the generated
  factory call. `sending String` works; forwarding a retained non-`Sendable`
  object outside the main actor can still be rejected by Swift. Route
  construction itself is not an exclusive transfer. Annotations inside closure
  parameter/result types are preserved.

## Use the generated types

- `Destinations` — pass it to `route(to:)`, `present(_:as:)`, `setRoot(_:)`,
  `setDetail(_:)`, and container initializers.
- `Destinations.Meta` — used by `popToFirst(_:)`, `isInStack(_:)`,
  `selectFirstTab(_:)`, `badge(for:)`, `shouldSelect(tab:isReselection:)`,
  and `\.destination.meta`. Queries and `.distinct` compare `Meta`, so
  `.detail(id: 1)` matches `.detail(id: 2)`.
- ``Destinationable`` conformance, so the framework can build a
  ``Destination`` from each case.

## Rules

Route factories must be synchronous, non-throwing instance methods with
unique names and storable parameter types. These are compile errors:

- Two routes with the same base name. Rename one.
- Generic or opaque (`some View`) parameters, variadic, or `inout` parameters.
- `unavailable`, `obsoleted`, or Swift-version availability on a route. Use
  `#if` instead.
- `@Scaffoldable` on a non-class, or on a class conforming to none of the
  four coordinator protocols.
- Non-literal macro options. Pass `true` or `false` directly.

## See Also

- <doc:Essentials>
- <doc:Flows>
