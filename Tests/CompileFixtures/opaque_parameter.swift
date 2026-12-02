import SwiftUI
import Observation
import Scaffolding
@MainActor @Observable @Scaffoldable
final class Probe: FlowCoordinatable {
    var stack = FlowStack<Probe>(root: .home)
    @Route func home() -> some View { EmptyView() }

    @Route func detail(_ content: some View) -> some View { content }
}
