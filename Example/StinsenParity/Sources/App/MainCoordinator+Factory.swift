import SwiftUI
import Scaffolding

// MARK: - Factory
// Where each route's screen is actually assembled: views get their
// dependencies here, child coordinators get theirs. The route table stays
// in the class body because @Scaffoldable scans only the class
// declaration — a route in an extension generates no case — while
// these `make…` helpers carry no @Route, so they are never routes.

extension MainCoordinator {
    func makeUnauthenticated() -> UnauthenticatedCoordinator {
        UnauthenticatedCoordinator(toasts: toasts)
    }

    /// Two shells, one route each. Everything below the shell — the
    /// four flows, the create sub-flow, the deep links — is the same
    /// either way; only the container differs.
    func makeAuthenticated(user: User) -> AuthenticatedCoordinator {
        AuthenticatedCoordinator(user: user, toasts: toasts)
    }

    func makeAuthenticatedSplit(user: User) -> AuthenticatedSplitCoordinator {
        AuthenticatedSplitCoordinator(user: user, toasts: toasts)
    }

    /// The shell route that suits a layout: tabs on iPhone, columns on
    /// iPad and Mac.
    static func shell(for user: User, layout: ShellLayout) -> Destinations {
        layout == .split ? .authenticatedSplit(user: user) : .authenticated(user: user)
    }
}
