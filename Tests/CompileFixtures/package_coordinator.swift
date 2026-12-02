import SwiftUI
import Observation
import Scaffolding

@MainActor @Observable @Scaffoldable
package final class FeatureCoordinator: FlowCoordinatable {
    package var stack = FlowStack<FeatureCoordinator>(root: .home)
    package init() {}
    @Route func home() -> some View { EmptyView() }
}
