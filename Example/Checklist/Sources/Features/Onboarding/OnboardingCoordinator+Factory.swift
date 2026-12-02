import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// ViewModels here, child coordinators get their dependencies. The
// route table stays in the class body because @Scaffoldable scans
// only the class declaration — a route in an extension generates no case — while these `make…` helpers carry no @Route, so they are never routes.

extension OnboardingCoordinator {
    func makeWelcome() -> (some View, some View) {
        (WelcomeView(), pageLabel("Welcome", symbol: "hand.wave"))
    }

    func makePreferences() -> (some View, some View) {
        (PreferencesStepView(viewModel: OnboardingViewModel(store: store)),
         pageLabel("Preferences", symbol: "slider.horizontal.3"))
    }

    func makeReady() -> (some View, some View) {
        (ReadyView(), pageLabel("Ready", symbol: "checkmark.seal"))
    }
}
