import SwiftUI
import Scaffolding

/// First-launch flow as a **paged** experience: welcome → preferences →
/// ready, swipeable with page dots.
///
/// Pages are tabs, not pushes, so this is a `TabCoordinatable` with the
/// native bar hidden and `.page` style applied in `customize(_:)`. Which
/// page is showing stays coordinator state — no `@State` page index in a
/// view — and the buttons simply select a tab. Each route also returns a
/// label, which macOS (where paging doesn't exist) renders as a normal
/// labelled tab strip.
///
/// The result is delivered through the closure the presenter installed at
/// construction time; `AppCoordinator` then swaps the root.
@MainActor
@Observable
@Scaffoldable
final class OnboardingCoordinator: @MainActor TabCoordinatable {
    var tabItems = TabItems<OnboardingCoordinator>(
        tabs: [.welcome, .preferences, .ready],
        visibility: .hidden          // the page dots are the only chrome
    )

    // Read by OnboardingCoordinator+Factory, so not file-private.
    let store: TodoStore
    private let onComplete: @MainActor () -> Void

    init(store: TodoStore, onComplete: @escaping @MainActor () -> Void) {
        self.store = store
        self.onComplete = onComplete
    }

    // MARK: Routes
    // The route table: one line per destination, with the bodies in
    // OnboardingCoordinator+Factory.swift. These declarations have to stay in the class
    // body — @Scaffoldable scans only the class declaration, so a route
    // moved to an extension generates no case.
    // (some View, some View) ⇒ a view-only tab plus its label.

    @Route func welcome() -> (some View, some View) { makeWelcome() }

    @Route func preferences() -> (some View, some View) { makePreferences() }

    @Route func ready() -> (some View, some View) { makeReady() }

    // Unmarked, so not a route: only @Route functions become destinations.
    // (Other coordinators declare it in an extension — both placements
    // appear in this app on purpose.)
    func customize(_ view: AnyView) -> some View {
        #if os(iOS)
        view
            .tabViewStyle(.page(indexDisplayMode: .never))
            .safeAreaInset(edge: .bottom) { PageIndicator() }
            .background(Color.groupedBackground.ignoresSafeArea())
        #else
        view
        #endif
    }
}

// MARK: - Page labels

extension OnboardingCoordinator {
    /// iOS pages must carry **no** label: the paged index view reuses tab
    /// images as its indicators, which replaces the page dots with icons.
    /// macOS has no page style, so there the label names the tab.
    func pageLabel(_ title: String, symbol: String) -> some View {
        #if os(iOS)
        EmptyView()
        #else
        Label(title, systemImage: symbol)
        #endif
    }
}

// MARK: - Pages
// Actions carry no @Route, so they are never routes.

extension OnboardingCoordinator {
    func showPreferences() { turnPage(to: .preferences) }
    func showReady() { turnPage(to: .ready) }

    /// Back to the first page, from wherever the user got to.
    func startOver() { turnPage(to: .welcome) }

    /// A paged `TabView` slides between pages when its *selection binding*
    /// changes inside an animation transaction. A swipe supplies one; a
    /// button tap does not, so a bare `selectFirstTab` snaps. Wrapping the
    /// selection here — rather than at each call site — keeps every entry
    /// point animated, including the page dots.
    private func turnPage(to page: Destinations.Meta) {
        withAnimation(.snappy) {
            // `_ =` because selectFirstTab returns Self for chaining.
            _ = selectFirstTab(page)
        }
    }

    func finish() { onComplete() }
}
