# Handling Deep Links

Turn a URL, notification, or quick action into one coordinator action that
walks the tree with typed handles.

## Overview

Declare each child route with a concrete return type. A
call that lands on it then returns the child as `Child?`, so a deep link is a
chain of ordinary calls:

```swift
extension AppCoordinator {
    func openProfile(userID: Int) {
        dismissAllModals()
        let profile = setRoot(.authenticated)?.selectFirstTab(.profile)
        profile?.popToRoot()
        profile?.route(to: .userDetail(id: userID))
    }
}
```

## Connect the entry point

```swift
WindowGroup {
    coordinator.view
        .onOpenURL { url in
            if let id = parseUserURL(url) { coordinator.openProfile(userID: id) }
        }
}
```

The view calls one action. The chain belongs to the coordinator that owns the
entry point, usually the root.

## Chain typed handles

| Coordinator | Methods that return a typed route's child |
|---|---|
| Every coordinator | `present` |
| Flow | `route`, `setRoot`, `popToFirst`, `popToLast` |
| Root | `setRoot` |
| Tab | `selectFirstTab`, `selectLastTab`, `appendTab`, `insertTab`; `select(index:expecting:)` and `select(id:expecting:)` take the type as an argument |
| Split | `setDetail`, `setContent`, `setSidebar` |

```swift
library.setDetail(.planet(id: 4))?   // PlanetFlowCoordinator?
    .route(to: .moon(id: 2))
```

To configure a child and then wait for its result, bind `awaiting:` to a
tuple; see <doc:ModalsAndResults#Configure-the-child-then-await>. To
suppress animation across the chain, see <doc:Essentials#Control-animation>.

## Defer a link until it can run

```swift
var pendingLink: DeepLink?

func handle(_ link: DeepLink) {
    guard session.isAuthenticated else { pendingLink = link; return }
    perform(link)
}

func signIn(token: AuthToken) {
    session = token
    setRoot(.authenticated)
    if let link = pendingLink { pendingLink = nil; perform(link) }
}
```

## Rules

- **Type the routes you chain through.**
  `@Route func authenticated() -> MainTabCoordinator` makes
  `setRoot(.authenticated)` return `MainTabCoordinator?`. A route declared
  `any Coordinatable` returns `Self`. A skipped step returns `nil` and ends
  the chain; earlier steps are not undone.
- **Never cache child references.** Each chain gets fresh handles.
- **Don't `await` between steps.** Navigation is synchronous.
- **Decide: reset or reuse.** `setRoot` always builds a fresh branch. Use
  `dismissAllModals()`, `popToRoot()`, or `setRoot` to land on a known
  state; skip them to keep the user's context.

Test a link by asserting the resulting tree; see
<doc:TestingCoordinators#Assert-the-tree>.

## See Also

- <doc:Essentials>
- <doc:Orientation>
- <doc:TestingCoordinators>
