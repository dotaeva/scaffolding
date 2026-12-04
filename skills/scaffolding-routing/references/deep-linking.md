# Deep linking — typed child resolution

Declare each child route you chain into with a concrete return type. Navigating to it then returns the child as `Child?`: `route`,
`present`, `setRoot`, `popToFirst` / `popToLast`, `selectFirstTab` /
`selectLastTab`, `appendTab` / `insertTab`, and the split-column setters all
do. A skipped policy or unavailable route returns nil and ends the chain. A
route returning `any Coordinatable` or a view returns `Self` instead. There is
no `expecting:` argument and no typed trailing closure on these calls.

For a push or presentation that also returns a dismissal result, bind
`awaiting:` to a tuple. This returns `(coordinator, result)` immediately:

```swift
let (settings, result) = present(.settings, awaiting: Void.self)
settings?.route(to: .account)
_ = await result()
```

Only the result closure suspends. See `async-navigation.md` for cancellation,
policy skips, and type mismatches. In an async context, an unbound
`let x = present(.settings, awaiting:)` picks the suspending form; destructure
to get the tuple.

## Walking the tree from a cold launch

```swift
@MainActor @Observable @Scaffoldable
final class AppCoordinator: @MainActor RootCoordinatable {
    var root = Root<AppCoordinator>(root: .unauthenticated)

    @Route func unauthenticated() -> any Coordinatable { LoginCoordinator() }
    @Route func authenticated() -> MainTabCoordinator { MainTabCoordinator() }

    /// Land on a user's profile from a URL / push / quick action.
    func openProfile(userId: Int) {
        setRoot(.authenticated)?           // MainTabCoordinator?
            .selectFirstTab(.profile)?     // ProfileCoordinator?, a typed tab route
            .route(to: .userDetail(id: userId))
    }
}
```

Entry point wiring:

```swift
WindowGroup {
    coordinator.view
        .onOpenURL { url in
            if let userId = parseUserURL(url) {
                coordinator.openProfile(userId: userId)
            }
        }
}
```

## Rules

- **Type the routes you chain through.** `@Route func authenticated() -> MainTabCoordinator` makes `setRoot(.authenticated)` return `MainTabCoordinator?`. A route declared `-> any Coordinatable` returns `Self`, so the chain would continue on the wrong coordinator.
- **Don't stash child-coordinator references** outside the chain to deep-link later. The typed overloads hand you the right reference at the right time; stored references go stale after root swaps.
- **Deep-linking lives on a coordinator** (or the orchestrator owning the URL/push entry point). A view dispatching multiple `route`/`setRoot` calls in sequence is a smell — wrap the sequence in one coordinator method and have the view call it.
- Tab-selection variants resolve tabs eagerly, so chains work on cold launch before the `TabView` has rendered.
- For restoring *arbitrary* positions (rather than known deep-link targets), prefer navigation-state capture/restore — see the `scaffolding-state-restoration` skill.
