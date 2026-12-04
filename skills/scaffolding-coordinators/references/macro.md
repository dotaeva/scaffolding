# The `@Scaffoldable` macro

`@Scaffoldable` is a member macro applied to a **class** that conforms to `FlowCoordinatable`, `TabCoordinatable`, `RootCoordinatable`, or `SplitCoordinatable`. A function in the **class body** marked `@Route` is a route. Nothing is inferred from return types, and **extensions** are never scanned (a member macro sees only the attached declaration): `@Route` in an extension generates no case, so routes must live in the class body. Extensions are the recommended home for actions, deep links, computed chrome, and `customize(_:)`. The macro generates:

- a `Destinations` enum with one case per `@Route` function (associated values mirror the function's parameters),
- a nested `Destinations.Meta` enum (case names without associated values, conforming to `DestinationMeta`) used by `popToFirst/Last`, `selectFirstTab`, `isInStack`, `shouldSelect`, etc.,
- a `value(for:)` bridge the framework uses to resolve cases into live `Destination` values.

```swift
@MainActor @Observable @Scaffoldable
final class HomeCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<HomeCoordinator>(root: .home)

    @Route func home() -> some View { HomeView() }
    @Route func detail(item: Item) -> some View { DetailView(item: item) }
}

// Generated (conceptually):
// enum Destinations { case home; case detail(item: Item); enum Meta { case home, detail } }
coordinator.route(to: .detail(item: planet))
```

Declaration order of the attributes doesn't matter, but the class must be a `class` (typically `final`), `@Observable`, and conform to exactly one of the four coordinator protocols.

The conformance may be spelled through a **refining protocol** — useful for sharing `customize(_:)` across several flows. The macro reads syntax only, so when the inheritance clause names no coordinator protocol directly it infers the kind from the declared state container (`FlowStack` / `TabItems` / `Root` / `SplitColumns`), in either spelling:

```swift
@MainActor protocol TabFlow: FlowCoordinatable { }
extension TabFlow {
    func customize(_ view: AnyView) -> some View { view.padding(.bottom, 60) }
}

@MainActor @Observable @Scaffoldable
final class HomeCoordinator: @MainActor TabFlow {
    var stack = FlowStack<HomeCoordinator>(root: .home)   // ⇒ flow coordinator
    @Route func home() -> some View { HomeView() }
}
```

## Route return types

`@Route` is required on every route. The return type decides the kind:

| Return type | Generates |
|---|---|
| `some View` | View destination |
| `any Coordinatable` | Child-coordinator destination |
| Concrete coordinator (`LoginCoordinator`) | Typed child-coordinator destination |
| `(Child, some View)` | Tab: coordinator + label view |
| `(some View, some View)` | Tab: content view + label view |
| `(Child, TabRole)` | Tab: coordinator + role |
| `(some View, TabRole)` | Tab: view + role |
| `(Child, some View, TabRole)` | Tab: coordinator + label + role |
| `(some View, some View, TabRole)` | Tab: view + label + role |

`Child` is `any Coordinatable` or a concrete coordinator type.

```swift
// ❌ Not a route — no attribute. No case is generated, whatever it returns.
func login() -> any Coordinatable { LoginCoordinator() }

// ✅ Route, untyped — navigating to it returns Self.
@Route func login() -> any Coordinatable { LoginCoordinator() }

// ✅ Route, typed — navigating to it returns LoginCoordinator?.
@Route func login() -> LoginCoordinator { LoginCoordinator() }
```

Diagnostics:

- `@Route` on `Void`, an optional, an array, a closure, or an unlisted tuple is a macro error. Any other named type (`Bool`, `String`) is taken to be a coordinator class and fails to compile in the generated code.
- A coordinator with no `@Route` that has a function returning `some View`, `any Coordinatable`, or a tab tuple of those is an error naming the missing attribute. Unmarked functions returning a concrete coordinator are not detected. This is what code written for inferred routes hits.
- If an app type named `Route` shadows the macro, write `@Scaffolding.Route`.

### Typed child routes

A route that returns a concrete coordinator is typed: every call that
reaches the child returns it with its own type: `route`, `present`, `setRoot`,
`popToFirst` / `popToLast`, `selectFirstTab` / `selectLastTab`, `appendTab` /
`insertTab`, `setDetail` / `setContent` / `setSidebar`. The call returns `nil`
when the request is skipped.

```swift
route(to: .login)?.route(to: .signUp)          // LoginCoordinator?
let (login, token) = present(.login, awaiting: AuthToken.self)
```

A typed tab names its child first in the tuple:
`@Route func home() -> (HomeCoordinator, some View)`. Routes inside
`#if` or marked `@available` are still routes but keep the untyped call, as do
calls that rely on a default argument. Prefer typed routes for any child that
other code chains into.

Tuple shapes and `TabRole` are only meaningful on a `TabCoordinatable`; using them on any non-tab coordinator (flow, root, split) emits a compiler **warning** (the extra tuple members are ignored).

## Parameters become case payloads

Argument labels and **default values** are preserved (internal parameter names are not part of the case); `_` labels stay unlabeled; `@escaping`/`@autoclosure` are stripped from the payload type:

```swift
@Route func detail(item: Item, editable: Bool = false) -> some View { ... }
@Route func login(onComplete: @escaping @MainActor (AuthToken) -> Void) -> any Coordinatable {
    LoginCoordinator(onComplete: onComplete)
}

// route(to: .detail(item: x))                    // default applies
// present(.login(onComplete: { token in ... }))  // closures ride along as payload
```

Defaulted calls use generated `@MainActor` convenience factories, so a default
may read the coordinator's actor-isolated static state. Explicitly supplied
arguments and the stored enum payload are unchanged. `#fileID` and `#line`
defaults describe the construction call site.

Closure typealiases declared in the class body are recognized, including
conditional `#if` branches, alias chains, and parenthesized function types.
An alias may be a closure in one branch and a value in another. For closure aliases declared
outside the class body, write `@escaping` explicitly when the route has default
arguments or returns a concrete coordinator; the macro cannot resolve those aliases. Payload types named `Meta`
or `Owner` keep their original meaning inside the generated route enum.
Source-location defaults also preserve the call site on `@autoclosure` parameters.

Top-level `sending` is removed from the stored payload type; the original route
factory keeps its annotation, and Swift checks the generated call to that
factory. `sending String` works, including defaults and Codable restoration.
Constructing a route does not promise an exclusive transfer: its payload can be
retained and reused. Swift may therefore reject forwarding a non-`Sendable`
payload to a `sending` factory outside the main actor. Prefer a `Sendable` value
or transfer the object into a coordinator action before constructing the route.
`sending` inside a closure parameter/result type is preserved.

Route `///` and `/** ... */` documentation is copied to the generated enum
case and default-argument factories. Implementation bodies and ordinary
comments are omitted; undocumented routes get no synthesized documentation.

Closure parameters are useful for repeated updates before dismissal; prefer `awaiting:` for a single result (see `scaffolding-routing` → `dismissal-and-results.md`).

## Helpers need no annotation

An unmarked function is never a route, in the class body or in an extension:

```swift
func customize(_ view: AnyView) -> some View { view.toolbar { /* shared toolbar */ } }
func emptyState(message: String) -> some View { ... }
func makeDebugCoordinator() -> any Coordinatable { ... }
```

There is no exclusion attribute; `@ScaffoldingIgnored` has been removed. Never put `@Route` on `customize(_:)`.

## Macro argument

```swift
@Scaffoldable(codable: Bool = false)
```

- `codable: true` — makes the generated `Destinations` enum conform to `Codable`, enabling `captureNavigationState()` / `restoreNavigationState(from:mode:)`. Every route function's parameters must then be `Codable` (the compiler enforces it). Closure parameters are incompatible with `codable: true`. See the `scaffolding-state-restoration` skill.

## Good coordinator hygiene

- Route functions stay declarative — construct the view/child coordinator, nothing else. Put imperative navigation in plain `Void` helpers (`func openSettings() { present(.settings) }`).
- One route function per screen or sub-flow; don't multiplex with parameters that change the returned view's whole identity.
- Views return `some View`; child coordinators return their concrete type, or `any Coordinatable` when one route builds different coordinators.

## Access, conditions, and diagnostics

Generated members preserve `public` and `package` access. Class-body `#if`,
`#elseif`, and `#else` routes retain their conditions, including nested blocks;
mutually exclusive branches can share a route name. OS-introduction `@available`
annotations guard factories at runtime; `Destinations.isAvailable` permits
checking decoded routes. Parameterless cases also keep the annotation. Swift
forbids introduction availability on payload-bearing cases, so those cases stay
constructible and their payload types must exist at the coordinator's deployment
floor. Navigation methods, seeded flow pushes, and seeded tabs skip unavailable
routes. An unavailable initial root or split column stays empty and logs a
fault; check `isAvailable` before choosing one.
Unsupported `unavailable`, `obsoleted`, and
Swift-language availability forms are diagnosed; use `#if` for those cases.

Route factories must be synchronous, nonthrowing instance methods. Overloads
with the same name, generic or opaque parameters, `inout`, and variadics are
not valid route payloads and receive diagnostics. Macro Boolean options require
literal `true` / `false`.
