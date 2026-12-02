import SwiftUI
import Testing
import Scaffolding

@MainActor @Observable @Scaffoldable(codable: true)
public final class DefaultFlow: FlowCoordinatable {
    static var defaultID = 42
    static var evaluations = 0
    public var stack = FlowStack<DefaultFlow>(root: .home)

    @Route func home() -> some View { EmptyView() }
    @Route func detail(id: Int = defaultID) -> some View { Text("\(id)") }
    @Route func labels(a: Int = nextID(), required: String, b: Int = defaultID) -> some View { EmptyView() }
    @Route func positional(_ a: Int = 1, _ b: Int = 2) -> some View { EmptyView() }
    @Route func mixed(_ a: Int = 1, label: String = "default", _ b: Int = 2) -> some View { EmptyView() }
    @Route func source(line: Int = #line, file: String = #fileID) -> some View { EmptyView() }

    static func nextID() -> Int {
        evaluations += 1
        return defaultID
    }
}

@MainActor @Observable @Scaffoldable
public final class ClosureDefaultFlow: FlowCoordinatable {
    public typealias Callback = @MainActor () -> Int
    public var stack = FlowStack<ClosureDefaultFlow>(root: .home)
    @Route func home() -> some View { EmptyView() }
    @Route func handler(id: Int = DefaultFlow.defaultID, callback: @escaping @MainActor () -> Int = { 7 }) -> some View { EmptyView() }
    @Route func autoclosure(value: @autoclosure @MainActor () -> Int = DefaultFlow.defaultID) -> some View { Text("\(value())") }
    @Route func aliasHandler(id: Int = 42, callback: @escaping Callback = { 7 }) -> some View { EmptyView() }
}

@MainActor @Suite("Generated route defaults", .serialized)
struct RouteDefaultTests {
    @Test func isolatedDefaultsAreEvaluatedWhenConstructingTheRoute() throws {
        defer { DefaultFlow.defaultID = 42 }
        DefaultFlow.defaultID = 51
        let first = DefaultFlow.Destinations.detail()
        DefaultFlow.defaultID = 61
        let second = DefaultFlow.Destinations.detail()
        if case .detail(let id) = first { #expect(id == 51) }
        else { Issue.record("Wrong route") }
        if case .detail(let id) = second { #expect(id == 61) }
        else { Issue.record("Wrong route") }
        // Stored payloads and the synthesized Codable representation stay intact.
        let data = try JSONEncoder().encode(first)
        let copy = try JSONDecoder().decode(DefaultFlow.Destinations.self, from: data)
        if case .detail(let id) = copy { #expect(id == 51) }
        else { Issue.record("Wrong decoded route") }
    }

    @Test func labeledDefaultsSupportEveryOmissionWithoutExtraEvaluation() {
        DefaultFlow.evaluations = 0
        let routes: [DefaultFlow.Destinations] = [
            .labels(required: "both"),
            .labels(a: 9, required: "last"),
            .labels(required: "first", b: 8),
            .labels(a: 9, required: "neither", b: 8),
        ]
        let expected = [(42, 42), (9, 42), (42, 8), (9, 8)]
        for (route, values) in zip(routes, expected) {
            guard case .labels(let a, _, let b) = route else { Issue.record("Wrong route"); continue }
            #expect(a == values.0)
            #expect(b == values.1)
        }
        #expect(DefaultFlow.evaluations == 2)
    }

    @Test func unlabeledDefaultsKeepLeftToRightArgumentMatching() {
        let routes: [DefaultFlow.Destinations] = [.positional(), .positional(9), .positional(9, 8)]
        for (route, values) in zip(routes, [(1, 2), (9, 2), (9, 8)]) {
            guard case .positional(let a, let b) = route else { Issue.record("Wrong route"); continue }
            #expect(a == values.0)
            #expect(b == values.1)
        }
        let mixed: [DefaultFlow.Destinations] = [
            .mixed(), .mixed(9), .mixed(label: "x"), .mixed(label: "x", 8),
            .mixed(9, label: "x"), .mixed(9, 8), .mixed(9, label: "x", 8),
        ]
        let expected = [(1, "default", 2), (9, "default", 2), (1, "x", 2), (1, "x", 8),
                        (9, "x", 2), (9, "default", 8), (9, "x", 8)]
        for (route, values) in zip(mixed, expected) {
            guard case .mixed(let a, let label, let b) = route else { Issue.record("Wrong route"); continue }
            #expect(a == values.0)
            #expect(label == values.1)
            #expect(b == values.2)
        }
    }

    @Test func sourceLocationDefaultsReferToTheCaller() {
        let expectedLine = #line + 1
        let route = DefaultFlow.Destinations.source()
        guard case .source(let line, let file) = route else { Issue.record("Wrong route"); return }
        #expect(line == expectedLine)
        #expect(file == #fileID)
    }

    @Test func closuresAndAutoclosuresRemainStoredClosures() {
        let routes: [ClosureDefaultFlow.Destinations] = [
            .handler(), .handler(id: 8), .handler(callback: { 9 }), .handler(id: 8, callback: { 9 }),
        ]
        for (route, values) in zip(routes, [(42, 7), (8, 7), (42, 9), (8, 9)]) {
            guard case .handler(let id, let callback) = route else { Issue.record("Wrong route"); continue }
            #expect(id == values.0)
            #expect(callback() == values.1)
        }
        guard case .autoclosure(let value) = ClosureDefaultFlow.Destinations.autoclosure() else {
            Issue.record("Wrong route"); return
        }
        #expect(value() == 42)
        let aliased: [ClosureDefaultFlow.Destinations] = [.aliasHandler(), .aliasHandler(callback: { 9 })]
        for (route, expected) in zip(aliased, [7, 9]) {
            guard case .aliasHandler(let id, let callback) = route else { Issue.record("Wrong route"); continue }
            #expect(id == 42)
            #expect(callback() == expected)
        }
    }
}
