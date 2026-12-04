import Observation
import Scaffolding

// No SwiftUI import: the generated typed members must not need one.
@MainActor @Observable @Scaffoldable public final class Child: FlowCoordinatable { public var stack = FlowStack<Child>(root: .next); public init() {}; @Route public func next() -> Child { .init() } }

@MainActor @Observable @Scaffoldable public final class Probe: RootCoordinatable {
    public var root = Root<Probe>(root: .child)
    public init() {}
    @Route public func child() -> Child { .init() }
    @Route public func tagged(_ tag: String, handler: @escaping () -> Void) -> Child { .init() }
}

@MainActor public func consume(_ probe: Probe) {
    let child: Child? = probe.setRoot(.child)?.route(to: .next)?.present(.next, as: .fullScreenCover)
    _ = child
    let tagged: Child? = probe.present(.tagged("a", handler: {}))
    _ = tagged
}
