# Migrating from Stinsen

Move route declarations, environment access, and navigation calls to
Scaffolding one flow at a time.

## Overview

Both libraries put navigation on coordinators. In Scaffolding, routes are
class-body functions, views read the coordinator itself, and the framework
places native containers for you. The
[Stinsen Parity example](https://github.com/dotaeva/scaffolding/tree/main/Example/StinsenParity)
ports [Stinsen's](https://github.com/rundfunk47/stinsen) login, todo, and tab demo.

> Important: Scaffolding needs Swift 6.2 / Xcode 26 or later and iOS 18,
> macOS 15, Mac Catalyst 18, tvOS 18, or watchOS 11. Check this first.

## Map the concepts

| Stinsen | Scaffolding |
|---|---|
| `NavigationCoordinatable` | ``FlowCoordinatable`` |
| `TabCoordinatable` | ``TabCoordinatable`` |
| Multiple `@Root` routes | ``RootCoordinatable`` |
| `NavigationViewCoordinator` | Return the child coordinator directly |
| `ViewWrapperCoordinator` | `customize(_:)` |
| `NavigationStack(initial:)` | ``FlowStack`` |
| `TabChild(startingItems:)` | ``TabItems`` |
| `@Root` / `@Route` properties | Class-body route functions |
| `@EnvironmentObject` router | `@Environment(MyCoordinator.self)` |
| Global router lookup | Initializer injection or `ancestor(ofType:)` |
| `.view()` | `.view` |

When one file imports both libraries, qualify ambiguous names, such as
`Scaffolding.Coordinatable`.

Each section below shows the same code twice in one listing: Stinsen first,
Scaffolding after it. Both halves declare the same routes and end at the same call site.

## Key paths become enum cases

Stinsen names a route with a key path to a property and passes its input as a
separate argument. Scaffolding generates one enum case per route, and the
case carries its own input.

```swift
// Stinsen
@Route(.push) var todo = makeTodo

func makeTodo(input: (id: UUID, editable: Bool)) -> some View {
    TodoScreen(id: input.id, editable: input.editable)
}

router.route(to: \.todo, (id: id, editable: true))

// Scaffolding
@Route func todo(id: UUID, editable: Bool = false) -> some View {
    TodoScreen(id: id, editable: editable)
}

coordinator.route(to: .todo(id: id, editable: true))
```

- **Autocomplete.** Typing `.` after `route(to:` lists exactly the
  coordinator's routes, each with its parameter labels. A key path completes
  against the coordinator's properties, and the input argument is a second,
  unlabeled slot.
- **Several values.** A Stinsen route takes one input, so two values travel as
  a tuple or a struct. A Scaffolding route takes any number of labeled
  parameters, with default values.
- **One value to pass around.** `.todo(id: id)` is a complete destination. You
  can store it, return it from a function, seed a stack with it, and, with
  `@Scaffoldable(codable: true)`, save and restore it.
- **Comparison.** The payload-free `Destinations.Meta` cases are `Equatable`,
  so `tab == .todos`, `isRoot(.authenticated)`, and `popToFirst(.todo)` are
  plain enum comparisons.

## Mount the app

```swift
// Stinsen
@main
struct TodoApp: App {
    private let coordinator = MainCoordinator()

    var body: some Scene {
        WindowGroup {
            coordinator.view()
        }
    }
}

// Scaffolding
@main
struct TodoApp: App {
    @State private var coordinator = MainCoordinator()

    var body: some Scene {
        WindowGroup {
            coordinator.view
        }
    }
}
```

`view` is a property, and the coordinator is `@Observable`, so the scene holds
it in `@State`.

## Convert a flow

A login root, a pushed forgot-password screen, and a registration child flow
presented as a sheet.

```swift
// Stinsen
import SwiftUI
import Stinsen

final class UnauthenticatedCoordinator: NavigationCoordinatable {
    let stack = NavigationStack(initial: \UnauthenticatedCoordinator.login)

    @Root var login = makeLogin
    @Route(.push) var forgotPassword = makeForgotPassword
    @Route(.modal) var registration = makeRegistration

    @ViewBuilder func makeLogin() -> some View { LoginScreen() }
    @ViewBuilder func makeForgotPassword() -> some View { ForgotPasswordScreen() }
    func makeRegistration() -> NavigationViewCoordinator<RegistrationCoordinator> {
        NavigationViewCoordinator(RegistrationCoordinator())
    }
}

struct LoginScreen: View {
    @EnvironmentObject private var router: UnauthenticatedCoordinator.Router

    var body: some View {
        Form {
            Button("Forgot password") { router.route(to: \.forgotPassword) }
            Button("Register") { router.route(to: \.registration) }
        }
    }
}

// Scaffolding
import SwiftUI
import Scaffolding

@MainActor @Observable @Scaffoldable
final class UnauthenticatedCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<UnauthenticatedCoordinator>(root: .login)

    @Route func login() -> some View { LoginScreen() }
    @Route func forgotPassword() -> some View { ForgotPasswordScreen() }
    @Route func registration() -> RegistrationCoordinator { RegistrationCoordinator() }
}

struct LoginScreen: View {
    @Environment(UnauthenticatedCoordinator.self) private var coordinator

    var body: some View {
        Form {
            Button("Forgot password") { coordinator.route(to: .forgotPassword) }
            Button("Register") { coordinator.present(.registration) }
        }
    }
}
```

1. Replace each `@Root` / `@Route` property and its `make…` function with one
   **class-body** function marked ``Route()``. The function name is the case.
2. Return `some View` for a screen and the concrete coordinator for a child
   flow. Return `any Coordinatable` only when one route builds different
   coordinators.
3. Name the root in `FlowStack(root:)`. The root is an ordinary route.
4. Drop the transition from the declaration. The call site chooses:
   `route(to:)` pushes and `present(_:as:)` presents.
5. Remove `NavigationViewCoordinator`. A presented flow gets its own stack; a
   pushed flow shares its host's. Never add a `NavigationStack` in a route.
6. Read the coordinator itself with `@Environment`; there is no router type.
   Ancestor coordinators are injected too.

## Pass input and choose the presentation

A list, a pushed detail that takes an identifier, and a full-screen child
flow.

```swift
// Stinsen
final class TodosCoordinator: NavigationCoordinatable {
    let stack = NavigationStack(initial: \TodosCoordinator.todos)

    @Root var todos = makeTodos
    @Route(.push) var todo = makeTodo
    @Route(.fullScreen) var createTodo = makeCreateTodo

    @ViewBuilder func makeTodos() -> some View { TodosScreen() }
    @ViewBuilder func makeTodo(id: UUID) -> some View { TodoScreen(id: id) }
    func makeCreateTodo() -> NavigationViewCoordinator<CreateTodoCoordinator> {
        NavigationViewCoordinator(CreateTodoCoordinator())
    }
}

struct TodosScreen: View {
    @EnvironmentObject private var router: TodosCoordinator.Router
    @EnvironmentObject private var store: TodosStore

    var body: some View {
        List(store.todos) { todo in
            Button(todo.name) { router.route(to: \.todo, todo.id) }
        }
        .toolbar {
            Button("Add") { router.route(to: \.createTodo) }
        }
    }
}

// Scaffolding
@MainActor @Observable @Scaffoldable
final class TodosCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<TodosCoordinator>(root: .todos)

    @Route func todos() -> some View { TodosScreen() }
    @Route func todo(id: UUID) -> some View { TodoScreen(id: id) }
    @Route func createTodo() -> CreateTodoCoordinator { CreateTodoCoordinator() }
}

struct TodosScreen: View {
    @Environment(TodosCoordinator.self) private var coordinator
    @Environment(TodosStore.self) private var store

    var body: some View {
        List(store.todos) { todo in
            Button(todo.name) { coordinator.route(to: .todo(id: todo.id)) }
        }
        .toolbar {
            Button("Add") { coordinator.present(.createTodo, as: .fullScreenCover) }
        }
    }
}
```

- Route parameters are labeled associated values, so a route can take several.
- `route(to: .todo(id: todo.id), policy: .distinct)` skips a double tap. The
  policy compares cases, not associated values.
- A sheet's detents and drag indicator are SwiftUI modifiers on the presented
  content; see <doc:ModalsAndResults>.

## Go back and dismiss

```swift
// Stinsen
router.popLast()             // the last push or modal
router.popToRoot()           // everything above the root
router.dismissCoordinator()  // the whole child flow, from inside it

// Scaffolding
coordinator.pop()                 // the last push or modal; pop(1) stops at the root
coordinator.popToRoot()           // everything above the root
coordinator.dismissCoordinator()  // the whole child flow, from inside it
```

On an empty stack Stinsen's `popLast()` does nothing, while `pop()` dismisses
the coordinator. Scaffolding adds `dismissPresentedModal()` for the visible
sheet or cover, and `popToFirst(_:)` replaces `try focusFirst(_:)` for
returning to a route already on the stack. A view can also use SwiftUI's
`@Environment(\.dismiss)`; the coordinator's state follows.

## Return a result

The create flow hands a new `Todo` back to the list. Stinsen passes a closure
in as route input; Scaffolding awaits the value.

```swift
// Stinsen
// In TodosCoordinator
@Route(.fullScreen) var createTodo = makeCreateTodo

func makeCreateTodo(
    onCreate: @escaping (Todo) -> Void
) -> NavigationViewCoordinator<CreateTodoCoordinator> {
    NavigationViewCoordinator(CreateTodoCoordinator(onCreate: onCreate))
}

// In TodosScreen
Button("Add") {
    router.route(to: \.createTodo, { todo in store.add(todo) })
}

final class CreateTodoCoordinator: NavigationCoordinatable {
    let stack = NavigationStack(initial: \CreateTodoCoordinator.create)
    let onCreate: (Todo) -> Void

    init(onCreate: @escaping (Todo) -> Void) {
        self.onCreate = onCreate
    }

    @Root var create = makeCreate

    @ViewBuilder func makeCreate() -> some View { CreateTodoScreen(onCreate: onCreate) }
}

struct CreateTodoScreen: View {
    @EnvironmentObject private var router: CreateTodoCoordinator.Router
    let onCreate: (Todo) -> Void
    @State private var name = ""

    var body: some View {
        Form {
            TextField("Name", text: $name)
            Button("Create") {
                onCreate(Todo(name: name))
                router.dismissCoordinator()
            }
            Button("Cancel", role: .cancel) { router.dismissCoordinator() }
        }
    }
}

// Scaffolding
// In TodosCoordinator
@Route func createTodo() -> CreateTodoCoordinator { CreateTodoCoordinator() }

// In TodosScreen
Button("Add") {
    Task {
        let todo = await coordinator.present(.createTodo, as: .fullScreenCover, awaiting: Todo.self)
        if let todo { store.add(todo) }
    }
}

@MainActor @Observable @Scaffoldable
final class CreateTodoCoordinator: @MainActor FlowCoordinatable {
    var stack = FlowStack<CreateTodoCoordinator>(root: .create)

    @Route func create() -> some View { CreateTodoScreen() }
}

struct CreateTodoScreen: View {
    @Environment(CreateTodoCoordinator.self) private var coordinator
    @State private var name = ""

    var body: some View {
        Form {
            TextField("Name", text: $name)
            Button("Create") {
                coordinator.dismissCoordinator(returning: Todo(name: name))
            }
            Button("Cancel", role: .cancel) { coordinator.dismissCoordinator() }
        }
    }
}
```

The route and the child's initializer do not change to carry a result. An
ordinary dismissal resumes the caller with `nil`. Keep a constructor closure
only for repeated updates before dismissal.

## Switch between roots

Signed-out and signed-in branches, chosen at launch and swapped on sign-in
and sign-out. Stinsen declares two `@Root` routes on a navigation
coordinator; Scaffolding has a coordinator type for this.

```swift
// Stinsen
final class MainCoordinator: NavigationCoordinatable {
    var stack: Stinsen.NavigationStack<MainCoordinator>

    init(user: User? = nil) {
        if let user {
            stack = NavigationStack(initial: \MainCoordinator.authenticated, user)
        } else {
            stack = NavigationStack(initial: \MainCoordinator.unauthenticated)
        }
    }

    @Root var unauthenticated = makeUnauthenticated
    @Root var authenticated = makeAuthenticated

    func makeUnauthenticated() -> NavigationViewCoordinator<UnauthenticatedCoordinator> {
        NavigationViewCoordinator(UnauthenticatedCoordinator())
    }
    func makeAuthenticated(user: User) -> AuthenticatedCoordinator {
        AuthenticatedCoordinator(user: user)
    }
}

// In LoginScreen
@EnvironmentObject private var main: MainCoordinator.Router

Button("Sign in") { main.root(\.authenticated, user) }

// In ProfileScreen
@EnvironmentObject private var main: MainCoordinator.Router

Button("Sign out") { main.root(\.unauthenticated) }

// Scaffolding
@MainActor @Observable @Scaffoldable
final class MainCoordinator: @MainActor RootCoordinatable {
    var root: Root<MainCoordinator>

    init(user: User? = nil) {
        if let user {
            root = Root(root: .authenticated(user: user))
        } else {
            root = Root(root: .unauthenticated)
        }
    }

    @Route func unauthenticated() -> UnauthenticatedCoordinator { UnauthenticatedCoordinator() }
    @Route func authenticated(user: User) -> AuthenticatedCoordinator {
        AuthenticatedCoordinator(user: user)
    }
}

// In LoginScreen
@Environment(MainCoordinator.self) private var main

Button("Sign in") { main.setRoot(.authenticated(user: user)) }

// In ProfileScreen
@Environment(MainCoordinator.self) private var main

Button("Sign out") { main.setRoot(.unauthenticated) }
```

- Stinsen's `root` does nothing when that root is already active. `setRoot`
  always builds a fresh branch and removes the old one with its descendants;
  check `isRoot(_:)` first to keep Stinsen's behavior.
- Stinsen's `root(_:_:)` needs an `Equatable` input, so `User` is `Equatable`
  there.
- Modals the root coordinator presented itself survive a swap; call
  `dismissAllModals()` when signing out should clear them.

## Convert tabs

Two tabs, each its own flow. Tapping the selected Todos tab pops it to its
root.

```swift
// Stinsen
final class AuthenticatedCoordinator: TabCoordinatable {
    var child = TabChild(startingItems: [
        \AuthenticatedCoordinator.home,
        \AuthenticatedCoordinator.todos,
    ])

    let user: User

    init(user: User) {
        self.user = user
    }

    @Route(tabItem: makeHomeTab) var home = makeHome
    @Route(tabItem: makeTodosTab, onTapped: onTodosTapped) var todos = makeTodos

    func makeHome() -> NavigationViewCoordinator<HomeCoordinator> {
        NavigationViewCoordinator(HomeCoordinator())
    }
    @ViewBuilder func makeHomeTab(isActive: Bool) -> some View {
        Label("Home", systemImage: "house")
    }

    func makeTodos() -> NavigationViewCoordinator<TodosCoordinator> {
        NavigationViewCoordinator(TodosCoordinator())
    }
    @ViewBuilder func makeTodosTab(isActive: Bool) -> some View {
        Label("Todos", systemImage: "folder")
    }

    func onTodosTapped(_ isRepeat: Bool, coordinator: NavigationViewCoordinator<TodosCoordinator>) {
        if isRepeat { coordinator.child.popToRoot() }
    }
}

// In HomeScreen
@EnvironmentObject private var tabs: AuthenticatedCoordinator.Router

Button("Show todos") { tabs.focusFirst(\.todos) }

// Scaffolding
@MainActor @Observable @Scaffoldable
final class AuthenticatedCoordinator: @MainActor TabCoordinatable {
    var tabItems = TabItems<AuthenticatedCoordinator>(tabs: [
        .home,
        .todos,
    ])

    let user: User

    init(user: User) {
        self.user = user
    }

    @Route func home() -> (HomeCoordinator, some View) {
        (HomeCoordinator(), Label("Home", systemImage: "house"))
    }

    @Route func todos() -> (TodosCoordinator, some View) {
        (TodosCoordinator(), Label("Todos", systemImage: "folder"))
    }

    func shouldSelect(tab: Destinations.Meta, isReselection: Bool) -> Bool {
        if isReselection, tab == .todos { selectFirstTab(.todos)?.popToRoot() }
        return true
    }
}

// In HomeScreen
@Environment(AuthenticatedCoordinator.self) private var tabs

Button("Show todos") { tabs.selectFirstTab(.todos) }
```

- One route returns the tab's content and its label. There is no `isActive`
  parameter; the system styles the selected tab.
- One `shouldSelect(tab:isReselection:)` replaces every `onTapped`. It runs
  for taps only; returning `false` vetoes a new selection. Stinsen's
  `onTapped` also fires for a programmatic `focusFirst`.
- Each tab flow supplies its own stack. No wrapper, and no `.child` hop.

## Share chrome

Both libraries wrap a coordinator's content in `customize(_:)`. Move a
`ViewWrapperCoordinator` there too.

```swift
// Stinsen
extension MainCoordinator {
    func customize(_ view: AnyView) -> some View {
        view.tint(.indigo)
    }
}

// Scaffolding
extension MainCoordinator {
    func customize(_ view: AnyView) -> some View {
        view.tint(.indigo)
    }
}
```

The code is the same. In Scaffolding `customize(_:)` is never a route; do not
mark it `@Route`.

## Deep link

Open one todo from a URL when the user is signed in: select the Todos tab and
push the detail.

```swift
// Stinsen
extension MainCoordinator {
    func open(_ url: URL) {
        guard let id = TodoLink(url: url)?.id,
              let authenticated: AuthenticatedCoordinator = hasRoot(\.authenticated)
        else { return }

        authenticated
            .focusFirst(\.todos)
            .child
            .popToRoot()
            .route(to: \.todo, id)
    }
}

// In the App
coordinator.view()
    .onOpenURL { coordinator.open($0) }

// Scaffolding
extension MainCoordinator {
    func open(_ url: URL) {
        guard let id = TodoLink(url: url)?.id,
              let authenticated = hierarchySnapshot()
                  .compactMap({ $0.coordinator as? AuthenticatedCoordinator }).first
        else { return }

        authenticated
            .selectFirstTab(.todos)?
            .popToRoot()
            .route(to: .todo(id: id))
    }
}

// In the App
coordinator.view
    .onOpenURL { coordinator.open($0) }
```

A typed tab returns its child, so the chain needs no `.child` hop. A skipped
step returns `nil` and ends the chain. See <doc:DeepLinking>.

## Reach a coordinator outside a view

A view model that navigates.

```swift
// Stinsen
final class EditorViewModel: ObservableObject {
    @RouterObject var router: NavigationRouter<TodosCoordinator>?

    func close() {
        router?.popLast()
    }
}

struct EditorScreen: View {
    @StateObject private var model = EditorViewModel()

    var body: some View {
        Button("Close") { model.close() }
    }
}

// Scaffolding
@MainActor @Observable
final class EditorViewModel {
    let coordinator: TodosCoordinator

    init(coordinator: TodosCoordinator) {
        self.coordinator = coordinator
    }

    func close() {
        coordinator.pop()
    }
}

struct EditorScreen: View {
    @State var model: EditorViewModel

    var body: some View {
        Button("Close") { model.close() }
    }
}
```

There is no global router store. The route that builds the screen passes the
coordinator in: `EditorScreen(model: EditorViewModel(coordinator: self))`.
From one coordinator, reach upward with `ancestor(ofType:)`.

## Translate calls

| Intent | Stinsen | Scaffolding |
|---|---|---|
| Push with input | `route(to: \.detail, itemID)` | `route(to: .detail(id: itemID))` |
| Present a sheet / cover | `@Route(.modal)`, `@Route(.fullScreen)` on the declaration | `present(.settings)`, `present(.player, as: .fullScreenCover)` |
| Prevent swipe dismissal | `@Route(.modalNonDismissible)` (2.0.14 and later) | `.interactiveDismissDisabled(true)` on the presented content |
| Go back | `popLast()` | `pop()` |
| Close the visible modal | `popLast()` | `dismissPresentedModal()` |
| Clear the flow | `popToRoot()` | `popToRoot()` |
| Return to a route already on the stack | `try focusFirst(\.detail)` | `popToFirst(.detail)` |
| Close the child flow | `dismissCoordinator()` | `dismissCoordinator()` |
| Switch the app branch | `root(\.authenticated, user)` | `setRoot(.authenticated(user: user))` on a root coordinator |
| Walk into a tab | `focusFirst(\.todos).child.popToRoot().route(to: \.todo, id)` | `selectFirstTab(.todos)?.popToRoot().route(to: .todo(id: id))`, with `.todos` a typed tab |
| Receive a completion value | A closure passed as route input | `await present(.limitPicker, awaiting: Decimal.self)`, answered by `dismissCoordinator(returning:)` |

## Migrate in order

1. Port a leaf flow and its views.
2. Check push, back, modal dismissal, and results.
3. Compose it into tabs or a root, then check deep links.
4. Port persistence last; see <doc:StateRestoration>.
5. Add coordinator tests; see <doc:TestingCoordinators>.

## Rules

- `pop()` can remove a modal, and on an empty stack it dismisses the
  coordinator.
- Modals queue per host. To stack a second modal, present it from the first
  modal's coordinator.
- `setRoot` always builds a fresh branch. Check `isRoot(_:)` first, and never
  use `setRoot` as a lookup.
- `.distinct` compares cases, not associated values.
- Cancelling an awaiting task returns `nil` and **leaves the screen open**.
  Keep constructor callbacks for repeated updates before dismissal.

## See Also

- <doc:Essentials>
- <doc:DefiningRoutes>
- <doc:ModalsAndResults>
