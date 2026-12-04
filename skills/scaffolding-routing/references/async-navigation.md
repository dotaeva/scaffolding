# Async navigation — suspend until dismissal

These APIs run on `@MainActor`. Standalone `awaiting:` calls suspend until the
destination leaves the hierarchy (pop, swipe, `dismissModal`,
`dismissCoordinator`, root swap). `awaiting:` bound to a tuple on a typed route
returns the child immediately and an async closure that waits for that removal.

## Wait-only push — flows only

Push and suspend until the screen is popped or otherwise removed:

```swift
_ = await route(to: .picker, awaiting: Void.self)
// Waiting ended; prefer awaiting: Value.self when completion needs a value.
applySelection()
```

`routeAndWait` has been removed; `awaiting: Void.self` replaces it.

## Wait-only presentation — all four coordinator types

Present a modal and suspend until it is dismissed:

```swift
_ = await present(.onboarding, as: .fullScreenCover, awaiting: Void.self)
// Dismissal alone does not prove onboarding completed.
```

`presentAndWait` has been removed; `awaiting: Void.self` replaces it.

## `route(to:awaiting:)` / `present(_:as:awaiting:)` — a typed result

Suspends until removal and returns the value the child coordinator handed back
via `dismissCoordinator(returning:)`, or the value a view route supplied
through `destination.dismiss(returning:)`. Closing without a result
yields `nil`:

```swift
// Presenter
func connectAccount() async {
    guard let token = await present(.login, awaiting: AuthToken.self) else {
        return                    // no result (dismissal, task cancellation, or mismatch)
    }
    session.store(token)
}

// Presented LoginCoordinator
func submit() {
    dismissCoordinator(returning: AuthToken(...))
}
```

A result of the wrong type also resumes with `nil` — keep the `awaiting:` type and the type passed to `dismissCoordinator(returning:)` in sync.

## `awaiting:` as a tuple — child now, result later

On a typed route, bind the call to a tuple when you need to
configure the child before waiting. The call itself takes no `await`:

```swift
let (picker, result) = route(to: .picker, awaiting: Item.self)
picker?.route(to: .favorites)
let item = await result()

let (login, token) = present(.login, as: .sheet, awaiting: AuthToken.self)
login?.route(to: .signUp)
let value = await token()
```

In an async context an unbound `let x = present(.login, awaiting:)` resolves to
the suspending form and asks for `await`; destructure to get the tuple.

The call is synchronous and returns
`(coordinator: T?, result: @MainActor () async -> Result?)`. Only `result()`
suspends. `present` supports flow, root, tab, and split coordinators.

- The tuple form exists only for typed routes; a view route or an
  `any Coordinatable` route has only the suspending form.
- If `.distinct` skips navigation, the tuple has a nil child and a closure
  that returns `nil` immediately; it does not wait on the existing route.
- A result delivered before waiting remains available. Repeated calls to
  `result()` observe the same destination and do not navigate again.
- No task starts automatically. Cancelling the task that calls `result()`
  returns `nil` for that wait, leaving the UI and other waiters in place.
- A task cancelled before navigation creates no destination. `Void.self`
  remains the wait-only result type.

## Notes

- `policy:` works as elsewhere; when `.distinct` skips the navigation, the call returns immediately (`nil` for `awaiting:`).
- Navigation takes no `onDismiss:` closure — the resumption *is* the dismissal signal.
- Standalone `awaiting:` calls and the combined tuple's result closure both
  support cancellation without dismissing the destination.
- Call them from `@MainActor` async contexts (a `Task` in a coordinator method, `.task` in a view). Typical shape:

```swift
func startExport() {
    Task {
        guard let format = await present(.formatPicker, awaiting: ExportFormat.self) else { return }
        await export(as: format)
    }
}
```

## Animation scopes

All four families expose `setTransitionAnimation(_:)`. Use
`withNavigationTransaction(animation: .disabled) { ... }` to suppress animation
across a synchronous chain, or `.custom(.easeInOut)` for a shared animation.
Scopes nest, restore on return/throw, and do not carry into new tasks.
