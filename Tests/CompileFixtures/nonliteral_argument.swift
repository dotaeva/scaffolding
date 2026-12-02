import SwiftUI
import Observation
import Scaffolding

@MainActor @Observable @Scaffoldable(codable: 1 == 2) final class Probe: FlowCoordinatable { var stack = FlowStack<Probe>(root: .home); @Route func home() -> some View { EmptyView() } }
