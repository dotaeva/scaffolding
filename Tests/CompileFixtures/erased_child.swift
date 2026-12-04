import SwiftUI
import Observation
import Scaffolding

@MainActor @Observable @Scaffoldable final class Child: FlowCoordinatable { var stack = FlowStack<Child>(root: .home); @Route func home() -> some View { EmptyView() } }

@MainActor @Observable @Scaffoldable final class Probe: FlowCoordinatable { var stack = FlowStack<Probe>(root: .home); @Route func home() -> some View { EmptyView() }; @Route func child() -> any Coordinatable { Child() } }
