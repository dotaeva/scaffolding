# Migrating from 3.x to 4.0

Mark your routes, return each child's concrete coordinator, and replace the
removed closure, sheet-configuration, and compatibility APIs.

## Overview

4.0 removes everything 3.x deprecated and changes how routes are declared.
Requirements are unchanged: Swift 6.2 / Xcode 26 and iOS 18, macOS 15,
Mac Catalyst 18, tvOS 18, or watchOS 11.

Work in this order. Each step leaves fewer errors for the next one.

1. Add `@Route` to every route function.
2. Delete `@ScaffoldingIgnored`.
3. Return the concrete coordinator from every child route.
4. Replace `expecting:` and typed trailing closures with the child the call
   returns.
5. Replace `onDismiss:` closures and the `…AndWait` calls with `awaiting:`.
6. Fix the remaining removed calls from the table in
   <doc:MigratingTo4#Replace-the-other-removed-APIs>.

## Mark every route

3.x inferred routes from return types. 4.0 infers nothing: a class-body
function is a route only when it carries ``Route()``.

```swift
// 3.x
func home() -> some View { HomeView() }
func settings() -> any Coordinatable { SettingsCoordinator() }

// 4.0
@Route func home() -> some View { HomeView() }
@Route func settings() -> SettingsCoordinator { .init() }
```

The child route also changes its return type; see
<doc:MigratingTo4#Return-the-concrete-coordinator>.

A coordinator you have not migrated reports one macro error,
"This coordinator declares no routes", next to missing-case errors at its
call sites. A coordinator you migrated halfway does not: its unmarked functions silently stop being routes, and the
first sign is a missing `Destinations` case at a call site. Mark all routes
of a coordinator in one pass.

- Tab tuples need `@Route` too.
- `@Route` in an extension still generates no case. Keep routes in the class
  body.
- If your app declares its own type named `Route`, write `@Scaffolding.Route`.

## Delete @ScaffoldingIgnored

Unmarked functions are never routes, so the attribute has been removed.
Delete it from `customize(_:)`, view builders, and coordinator factories;
they may stay in the class body.

```swift
// 3.x
@ScaffoldingIgnored
func customize(_ view: AnyView) -> some View { view.tint(.indigo) }

// 4.0
func customize(_ view: AnyView) -> some View { view.tint(.indigo) }
```

`@Route` on `customize(_:)`, or on a function that does not return a view,
a coordinator, or a tab tuple, is an error.

## Return the concrete coordinator

A child route can no longer return `any Coordinatable`. Return the
coordinator the route builds, alone or as a tab tuple's first element:

```swift
// 3.x
func settings() -> any Coordinatable { SettingsCoordinator() }
func home() -> (any Coordinatable, some View) {
    (HomeCoordinator(), Label("Home", systemImage: "house"))
}

// 4.0
@Route func settings() -> SettingsCoordinator { .init() }
@Route func home() -> (HomeCoordinator, some View) {
    (HomeCoordinator(), Label("Home", systemImage: "house"))
}
```

A route still written with `any Coordinatable` reports "@Route cannot return
any Coordinatable; name the concrete coordinator type". Its case is still
generated, so you get one error per route, not one per call site.

- **A route that built different coordinators** becomes one route per
  coordinator. Choose the route where you navigate:

  ```swift
  // 3.x
  func main() -> any Coordinatable {
      layout == .split ? MainSplitCoordinator() : MainTabCoordinator()
  }

  // 4.0
  @Route func tabs() -> MainTabCoordinator { .init() }
  @Route func split() -> MainSplitCoordinator { .init() }

  func showShell() {
      switch layout {
      case .tabs: setRoot(.tabs)
      case .split: setRoot(.split)
      }
  }
  ```

  A check such as `isRoot(.main)` becomes `isRoot(.tabs) || isRoot(.split)`.
  A restored snapshot names the route it was captured with, so check the root
  after restoring if the layout can differ between capture and restore.
- **A route that hosted a coordinator passed in** as `any Coordinatable`
  takes the concrete type as its parameter, one route per type.
- **In a `public` coordinator**, the typed call is as visible as its route
  function. Mark a route `public` to chain into it from another module. A
  route left internal may build an internal coordinator.
- **The child must be as visible as the route function.** A `private`
  coordinator class cannot be returned from an internal route.

## Chain through the returned child

Route-based calls no longer take `expecting:` or a typed trailing closure.
The call returns the route's coordinator instead:

```swift
// 3.x
func settings() -> any Coordinatable { SettingsCoordinator() }

route(to: .settings, expecting: SettingsCoordinator.self)?
    .route(to: .account)

// 4.0
@Route func settings() -> SettingsCoordinator { .init() }

route(to: .settings)?
    .route(to: .account)
```

The typed trailing closure becomes the same chain:

```swift
// 3.x
route(to: .settings) { (settings: SettingsCoordinator) in
    settings.route(to: .account)
}

// 4.0
route(to: .settings)?
    .route(to: .account)
```

This applies to `route`, `present`, `setRoot`, `popToFirst`, `popToLast`,
`selectFirstTab`, `selectLastTab`, `appendTab`, `insertTab`, `setDetail`,
`setContent`, and `setSidebar`.

- The call returns `nil` when the request is skipped. A view route still
  returns `Self`.
- Routes inside `#if` or marked `@available`, and calls that rely on a
  default argument, keep the untyped call and return `Self`.
- `select(index:expecting:)` and `select(id:expecting:)` are unchanged; an
  index or identifier carries no type.

See <doc:DefiningRoutes#Return-the-child-a-route-builds> and <doc:DeepLinking>.

## Await results instead of passing closures

Navigation takes no completion closures. The `onDismiss:` overloads,
`presentAndWait`, and `routeAndWait` have been removed; use `awaiting:`.

```swift
// 3.x
present(.login, onDismiss: { refresh() })

// 4.0
_ = await present(.login, awaiting: Void.self)
refresh()
```

```swift
// 3.x
await presentAndWait(.login)
await routeAndWait(to: .detail(id: id))

// 4.0
_ = await present(.login, awaiting: Void.self)
_ = await route(to: .detail(id: id), awaiting: Void.self)
```

`awaiting: Result.self` returns the value the child passed to
`dismissCoordinator(returning:)`, or `nil` for an ordinary dismissal.
From a synchronous action, wrap the call in a `Task`.

The 3.x call that combined `expecting:` with `awaiting:` drops `expecting:`
on a child route. Binding to a tuple returns immediately; only `result()`
suspends:

```swift
// 3.x
let (picker, result) = present(.picker, expecting: PickerCoordinator.self, awaiting: Item.self)

// 4.0
let (picker, result) = present(.picker, awaiting: Item.self)
picker?.route(to: .favorites)
let item = await result()
```

In an async context, `let x = present(.picker, awaiting: Item.self)` without
destructuring picks the suspending form and needs `await`.

A constructor callback on the child still works for repeated updates before
dismissal. See <doc:ModalsAndResults>.

## Move sheet configuration to SwiftUI

`ModalPresentationType` is now an enum with two cases, `.sheet` and
`.fullScreenCover`. The configured `.sheet(detents:dragIndicator:interactiveDismissDisabled:)`
factory, `SheetConfiguration`, and `destination.modalConfiguration` have been
removed. Apply the native modifiers to the presented view, or to a child
flow's container in `customize(_:)`:

```swift
// 3.x
func filters() -> some View {
    FiltersView()
}

present(.filters, as: .sheet(detents: [.medium], dragIndicator: .visible))

// 4.0
@Route func filters() -> some View {
    FiltersView()
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
}

present(.filters, as: .sheet)
```

Pass ordinary inputs to the route when the settings vary by call.

## Replace the other removed APIs

| 3.x | 4.0 |
|---|---|
| `replaceLast(with:)` | `pop()` then `route(to:)`, or `setRoot(_:)` for a new flow root |
| `setRootTransitionAnimation(_:)` | `setTransitionAnimation(_:)` |
| `restoreNavigationState(from:)` | `restoreNavigationState(from:mode:)` with `.replay` |
| `waitUntil(_:iterations:)` | `waitUntil(_:timeout:)` |
| `@Scaffoldable(injectsCoordinator: false)` | `@Scaffoldable`; see below |
| `select(index:) { child in }`, `select(id:) { child in }` | `select(index:expecting:)`, `select(id:expecting:)` |
| `resolveMeta(_:)` | `meta as? Destinations.Meta` |
| `view.environmentCoordinatable(_:)` | `.environment(coordinator)` |
| `setParent(_:)`, `setHasLayerNavigationCoordinatable(_:)`, and `setPresentedAs(_:)` on a coordinator; `setParent(_:)`, `setup(for:)`, and `isSetup` on a container | No replacement; the framework wires coordinators and containers |

### Drop injectsCoordinator

`@Scaffoldable(injectsCoordinator:)` has been removed. Every coordinator is
injected into its views' environment, and a view reads it from there:

```swift
// 3.x
@MainActor @Observable @Scaffoldable(injectsCoordinator: false)
final class PickerCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<PickerCoordinator>(root: .picker)

    func picker() -> some View { PickerScreen(coordinator: self) }
}

struct PickerScreen: View {
    let coordinator: PickerCoordinator
}

// 4.0
@MainActor @Observable @Scaffoldable
final class PickerCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<PickerCoordinator>(root: .picker)

    @Route func picker() -> some View { PickerScreen() }
}

struct PickerScreen: View {
    @Environment(PickerCoordinator.self) private var coordinator
}
```

Passing the coordinator through the initializer still works; only the flag
is gone. A view that reads a coordinator type gets the nearest one.

### Replace the top screen

`replaceLast` was one mutation; the replacement is two. Guard it, because
`pop()` removes the last stored entry, which may be a modal:

```swift
// 3.x
func showNext(_ id: Int) {
    replaceLast(with: .detail(id: id))
}

// 4.0
func showNext(_ id: Int) {
    guard !isPresentingModal else { return }
    if depth > 0 { pop() }
    route(to: .detail(id: id))
}
```

Use `setRoot(_:)` instead when the intent is a new flow root.

### Set the transition animation

```swift
// 3.x
app.setRootTransitionAnimation(.smooth)

// 4.0
app.setTransitionAnimation(.smooth)
```

Every coordinator family has `setTransitionAnimation(_:)`.

### Restore with an explicit mode

The mode-less restore replayed the snapshot above the current state. Pass
`.replay` to keep that behavior; `.replace` is the safer choice for seeded
stacks and repeated restores.

```swift
// 3.x
try app.restoreNavigationState(from: data)

// 4.0
try app.restoreNavigationState(from: data, mode: .replay)
```

### Wait against a deadline in tests

`waitUntil(_:timeout:)` returns `false` and records a test issue on timeout.
Guard on its result before awaiting work that cannot finish.

```swift
// 3.x
await waitUntil({ cards.isPresentingModal }, iterations: 100)
cards.dismissPresentedModal()

// 4.0
guard await waitUntil({ cards.isPresentingModal }, timeout: .seconds(2)) else { return }
cards.dismissPresentedModal()
```

## Check behavior that changed

- A child route call can return `nil`. Code that discarded the `Self` result
  of `route` or `present` compiles unchanged; code that chained on it now
  chains on the child, optionally.
- A route that returns a coordinator now runs its factory when the
  destination is created, not on first use. Tab and column children exist as
  soon as their container resolves, and `debugHierarchy()` no longer prints
  `(not yet created)`. Keep route factories free of side effects.
- The snapshot schema is unchanged. A route you rename while migrating no
  longer decodes and is skipped with its children; see
  <doc:StateRestoration>.
