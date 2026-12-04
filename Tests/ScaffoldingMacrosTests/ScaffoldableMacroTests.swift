import Testing
import SwiftBasicFormat
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import ScaffoldingMacros

@Suite("Scaffoldable syntax and diagnostics")
struct ScaffoldableMacroTests {
    private func expand(_ body: String, arguments: String = "", kind: String = "FlowCoordinatable", access: String = "") throws -> (String, [String]) {
        let file = Parser.parse(source: "@Scaffoldable\(arguments) \(access) final class Example: \(kind) {\n\(body)\n}")
        let declaration = try #require(file.statements.first?.item.as(ClassDeclSyntax.self))
        let attribute = try #require(declaration.attributes.first?.as(AttributeSyntax.self))
        let context = BasicMacroExpansionContext()
        let members = try ScaffoldableMacro.expansion(
            of: attribute, providingMembersOf: declaration, conformingTo: [], in: context
        )
        let source = members.map { $0.formatted().description }.joined(separator: "\n")
        #expect(!Parser.parse(source: source).hasError, "Generated declarations must parse: \(source)")
        return (source, context.diagnostics.map(\.message))
    }

    @Test(arguments: [
        "some SwiftUI.View", "Feature.ChildCoordinator",
        "(some View,\n some View)", "(ChildCoordinator,\n some View)",
        "(some SwiftUI.View, SwiftUI.TabRole)",
        "(Feature.ChildCoordinator, some SwiftUI.View, SwiftUI.TabRole)"
    ])
    func recognizesStructuredReturns(_ type: String) throws {
        let (source, diagnostics) = try expand("@Route func screen() -> \(type) { fatalError() }", kind: "Scaffolding.TabCoordinatable")
        #expect(source.contains("case `screen`"))
        #expect(diagnostics.isEmpty)
    }

    @Test(arguments: [
        "any Coordinatable", "any Scaffolding.Coordinatable",
        "(any Coordinatable,\n some View)", "(any Coordinatable, TabRole)",
        "(any Scaffolding.Coordinatable, some SwiftUI.View, SwiftUI.TabRole)"
    ])
    func erasedChildCoordinatorsAreDiagnosed(_ type: String) throws {
        let (source, diagnostics) = try expand("@Route func screen() -> \(type) { fatalError() }", kind: "TabCoordinatable")
        // The case stays, so the route reports one error, not one per call site.
        #expect(source.contains("case `screen`"))
        #expect(!source.contains("ChildRoute"))
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("cannot return any Coordinatable; name the concrete coordinator type") == true)
    }

    @Test(arguments: ["some View", "any Coordinatable", "(any Coordinatable, some View)", "ConcreteCoordinator", "Void"])
    func unmarkedFunctionsAreNeverRoutes(_ type: String) throws {
        let (source, diagnostics) = try expand("""
        @Route func home() -> some View { fatalError() }
        func helper() -> \(type) { fatalError() }
        func customize(_ view: AnyView) -> some View { view }
        """)
        #expect(source.contains("case `home`"))
        #expect(!source.contains("case `helper`"))
        #expect(!source.contains("case `customize`"))
        #expect(diagnostics.isEmpty)
    }

    @Test func aCoordinatorWithOnlyUnmarkedRoutesIsDiagnosed() throws {
        let (source, diagnostics) = try expand("""
        func home() -> some View { fatalError() }
        func settings() -> any Coordinatable { fatalError() }
        """)
        #expect(!source.contains("case `home`"))
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("mark each route function with @Route") == true)
    }

    @Test(arguments: ["() -> (any Coordinatable, TabRole)", "[any Coordinatable]", "Void"])
    func routeDiagnosesNonRouteReturns(_ type: String) throws {
        let (source, diagnostics) = try expand("@Route func helper() -> \(type) { fatalError() }")
        #expect(!source.contains("case `helper`"))
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("@Route requires a route return type") == true)
    }

    @Test func routeOnCustomizeIsDiagnosed() throws {
        let (source, diagnostics) = try expand("""
        @Route func home() -> some View { fatalError() }
        @Route func customize(_ view: AnyView) -> some View { view }
        """)
        #expect(source.contains("case `home`"))
        #expect(!source.contains("case `customize`"))
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("cannot be a route") == true)
    }

    @Test func concreteRoutesAddTypedTokensAndOverloads() throws {
        let (source, diagnostics) = try expand("""
        @Route func settings() -> SettingsCoordinator { fatalError() }
        @Scaffolding.Route func profile(id: Int, _ tag: String) -> Feature.ProfileCoordinator { fatalError() }
        @Route func preferences() -> SettingsCoordinator { fatalError() }
        """)
        #expect(diagnostics.isEmpty)
        #expect(source.contains("case `settings`"))
        #expect(source.contains("case `profile`(`id`: Int, String)"))
        #expect(source.contains("static var `settings`: ChildRoute<SettingsCoordinator>"))
        #expect(source.contains("static var `preferences`: ChildRoute<SettingsCoordinator>"))
        #expect(source.contains(
            "static func `profile`(`id` __scaffoldingArgument0: Int, _ __scaffoldingArgument1: String) -> ChildRoute<Feature.ProfileCoordinator>"
        ))
        // A fixed set of shims, however many typed routes there are: each verb
        // once for the child, plus route and present once more for the awaiting: tuple.
        for (verb, count) in [("func route<", 2), ("func setRoot<", 1), ("func present<", 2), ("func popToFirst<", 1), ("func popToLast<", 1)] {
            #expect(source.components(separatedBy: verb).count == count + 1, "expected \(count) of \(verb)")
        }
        #expect(source.contains("func route<__Child: Scaffolding.Coordinatable>(to typedRoute: ChildRoute<__Child>"))
        #expect(source.contains("awaiting resultType: __Result.Type) -> (coordinator: __Child?, result: @MainActor () async -> __Result?)"))
        // Case-only tokens for the verbs that take Destinations.Meta.
        #expect(source.contains("static var `profile`: ChildRouteMeta<Feature.ProfileCoordinator>"))
        // The shims forward to the library's underscored entry points.
        #expect(source.contains("self._route(to: typedRoute.destination, policy: policy, expecting: __Child.self)"))
        #expect(!source.contains("self.route(to: typedRoute.destination"))
    }

    @Test(arguments: [
        ("(HomeCoordinator, some View)", ", __scaffoldingRoute.1)"),
        ("(HomeCoordinator, TabRole)", ", __scaffoldingRoute.1)"),
        ("(Feature.HomeCoordinator, some View, TabRole)", ", __scaffoldingRoute.1, __scaffoldingRoute.2)")
    ])
    func typedTabTuplesNameTheChildFirst(_ type: String, _ rest: String) throws {
        let child = type.dropFirst().split(separator: ",")[0]
        let (source, diagnostics) = try expand(
            "@Route func home(id: Int) -> \(type) { fatalError() }", kind: "TabCoordinatable"
        )
        #expect(diagnostics.isEmpty)
        #expect(source.contains("case `home`(`id`: Int)"))
        #expect(source.contains("-> ChildRoute<\(child)>"))
        #expect(source.contains("static var `home`: ChildRouteMeta<\(child)>"))
        #expect(source.contains("(__scaffoldingRoute.0 as any Scaffolding.Coordinatable\(rest)"))
        for verb in ["func selectFirstTab<", "func selectLastTab<", "func appendTab<", "func insertTab<"] {
            #expect(source.contains(verb), "tabs should generate \(verb)")
        }
    }

    @Test(arguments: ["(HomeCoordinator, Int)", "(some View, HomeCoordinator)", "(HomeCoordinator, some View, Int)", "(TabRole, some View)"])
    func routeDiagnosesOtherTuples(_ type: String) throws {
        let (source, diagnostics) = try expand(
            "@Route func home() -> \(type) { fatalError() }", kind: "TabCoordinatable"
        )
        #expect(!source.contains("case `home`"))
        #expect(diagnostics.count == 1)
    }

    @Test(arguments: [
        ("RootCoordinatable", ["func setRoot<", "func present<"], ["func route<", "func setDetail<", "func selectFirstTab<", "ChildRouteMeta"]),
        ("TabCoordinatable", ["func selectFirstTab<", "func selectLastTab<", "func appendTab<", "func insertTab<", "func present<", "struct ChildRouteMeta<__Child>"], ["func route<", "func setRoot<", "func setDetail<", "func popToFirst<"]),
        ("SplitCoordinatable", ["func setSidebar<", "func setContent<", "func setDetail<", "func present<"], ["func route<", "func setRoot<", "func selectFirstTab<", "ChildRouteMeta"])
    ])
    func typedOverloadsFollowTheCoordinatorKind(_ kind: String, _ present: [String], _ absent: [String]) throws {
        let (source, diagnostics) = try expand(
            "@Route public func settings() -> SettingsCoordinator { fatalError() }", kind: kind, access: "public"
        )
        #expect(diagnostics.isEmpty)
        #expect(source.contains("public struct ChildRoute<__Child>"))
        for name in present { #expect(source.contains("public " + name), "\(kind) should generate \(name)") }
        for name in absent { #expect(!source.contains(name), "\(kind) should not generate \(name)") }
    }

    @Test(arguments: [
        ("public", "", ""), ("public", "public", "public "), ("public", "package", "package "),
        ("public", "fileprivate", "fileprivate "), ("package", "public", "package "), ("", "public", "")
    ])
    func typedTokensAreAsVisibleAsTheirRouteFunction(_ coordinator: String, _ route: String, _ token: String) throws {
        let (source, diagnostics) = try expand(
            "@Route \(route) func settings() -> SettingsCoordinator { fatalError() }", access: coordinator
        )
        #expect(diagnostics.isEmpty)
        // An internal route of a public coordinator may build an internal child.
        #expect(source.contains("\n    \(token)static var `settings`: ChildRoute<SettingsCoordinator>"))
        #expect(source.contains("\n    \(token)static var `settings`: ChildRouteMeta<SettingsCoordinator>"))
        let shimAccess = coordinator.isEmpty ? "" : coordinator + " "
        #expect(source.contains("\(shimAccess)struct ChildRoute<__Child>"))
    }

    @Test func coordinatorsWithoutChildRoutesGenerateNoTypedMembers() throws {
        let (source, _) = try expand("@Route func settings() -> some View { fatalError() }")
        #expect(!source.contains("ChildRoute"))
        #expect(!source.contains("typedRoute"))
    }

    @Test(arguments: ["SettingsCoordinator?", "(SettingsCoordinator, Int)", "[SettingsCoordinator]", "Void"])
    func routeDiagnosesNonClassReturns(_ type: String) throws {
        let (source, diagnostics) = try expand("@Route func settings() -> \(type) { fatalError() }")
        #expect(!source.contains("case `settings`"))
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("@Route requires a route return type") == true)
    }

    @Test func conditionalAndAvailabilityLimitedRoutesStayUntyped() throws {
        let (source, diagnostics) = try expand("""
        #if os(iOS)
        @Route func phone() -> PhoneCoordinator { fatalError() }
        #endif
        @available(iOS 26, *)
        @Route func future() -> FutureCoordinator { fatalError() }
        """)
        #expect(diagnostics.isEmpty)
        #expect(source.contains("case `phone`"))
        #expect(source.contains("case `future`"))
        #expect(!source.contains("ChildRoute"))
    }

    @Test(arguments: [
        "@Route func screen() async -> some View { fatalError() }",
        "@Route func screen() throws -> some View { fatalError() }",
        "@Route func screen<T>(value: T) -> some View { fatalError() }",
        "@Route func screen(value: some View) -> some View { fatalError() }",
        "@Route func screen(value: [some View]) -> some View { fatalError() }",
        "@Route static func screen() -> some View { fatalError() }",
        "@Route func screen(value: inout Int) -> some View { fatalError() }",
        "@Route func screen(value: inout sending String) -> some View { fatalError() }",
        "@Route func screen(values: Int...) -> some View { fatalError() }"
    ])
    func diagnosesUnsupportedRoutes(_ function: String) throws {
        let (_, diagnostics) = try expand(function)
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("Scaffolding route") == true)
    }

    @Test func conditionalClosureAliasesAreEscapingInDefaultFactories() throws {
        let (source, diagnostics) = try expand("""
        #if os(macOS)
        typealias Handler = () -> Int
        #elseif os(iOS)
        typealias Handler = @MainActor () -> Int
        #else
        #if DEBUG
        typealias Handler = (() -> Int)
        #else
        typealias Handler = () -> Int
        #endif
        #endif
        typealias Callback = Handler
        @Route func detail(callback: Callback = { 1 }) -> some View {}
        """)
        #expect(source.contains("@escaping Callback"))
        #expect(source.contains("#elseif os(iOS)"))
        #expect(source.contains("#if DEBUG"))
        #expect(diagnostics.isEmpty)
    }

    @Test func sendingIsRemovedFromStorageButStillCallsTheOriginalFactory() throws {
        let (source, diagnostics) = try expand("@Route func detail(value: sending String = \"default\") -> some View {}")
        #expect(diagnostics.isEmpty)
        #expect(source.contains("case `detail`(`value`: String)"))
        #expect(!source.contains("sending String"))
        #expect(source.contains("instance.`detail`(value: __scaffoldingArgument0)"))
    }

    @Test func nestedSendingFunctionParametersRemainInPayloadTypes() throws {
        let (source, diagnostics) = try expand("@Route func detail(callback: @escaping (sending String) -> Void) -> some View {}")
        #expect(diagnostics.isEmpty)
        #expect(source.contains("(sending String) -> Void"))
    }

    @Test func diagnosesOverloads() throws {
        let (_, diagnostics) = try expand("@Route func screen(id: Int) -> some View {} ; @Route func screen(name: String) -> some View {}")
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("unique names") == true)
    }

    @Test func rejectsNonliteralFlags() {
        #expect(throws: (any Error).self) {
            try expand("", arguments: "(codable: 1 == 2)")
        }
    }

    @Test func preservesAutoclosureDefaultAndNames() throws {
        let (source, diagnostics) = try expand("@Route func screen(instance: Int, meta: Int, value: @autoclosure () -> Bool = true) -> some View {}")
        #expect(source.contains("__scaffoldingArgument0"))
        #expect(source.contains("__scaffoldingArgument2()"))
        #expect(source.contains("meta: self.meta"))
        #expect(source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").contains("{ true }"))
        #expect(diagnostics.isEmpty)
    }

    @Test func preservesPackageAccess() throws {
        let (source, diagnostics) = try expand("@Route func home() -> some View {}", access: "package")
        for declaration in ["enum Destinations", "nonisolated enum Meta", "typealias Owner", "var meta", "var isAvailable", "func value"] {
            #expect(source.contains("package " + declaration))
        }
        #expect(diagnostics.isEmpty)
    }

    @Test func metaIsNonisolatedAndSendable() throws {
        // Under main-actor default isolation an inferred Equatable conformance
        // would be isolated, and DestinationMeta could not depend on it.
        let (source, diagnostics) = try expand("@Route func home() -> some View {}", access: "public")
        #expect(source.contains("public nonisolated enum Meta: DestinationMeta, Sendable"))
        #expect(diagnostics.isEmpty)
    }

    @Test func preservesMutuallyExclusiveBranches() throws {
        let (source, diagnostics) = try expand("""
        #if os(macOS)
        @Route func screen(id: Int) -> some View {}
        #elseif os(iOS)
        @Route func screen(name: String) -> some View {}
        #else
        #if DEBUG
        @Route func screen() -> some View {}
        #endif
        #endif
        """)
        #expect(source.contains("#elseif os(iOS)"))
        #expect(source.contains("#if DEBUG"))
        #expect(diagnostics.isEmpty)
        let (_, duplicates) = try expand("""
        @Route func screen() -> some View {}
        #if os(macOS)
        @Route func screen(id: Int) -> some View {}
        #endif
        """)
        #expect(duplicates.count == 1)
    }

    @Test func guardsAvailableFactories() throws {
        let (source, diagnostics) = try expand("@available(macOS 27, iOS 27, *) @Route func newer() -> some View {}")
        #expect(source.contains("@available(macOS 27, iOS 27, *)"))
        #expect(source.contains("#available(macOS 27, iOS 27, *)"))
        #expect(source.contains("return false"))
        #expect(diagnostics.isEmpty)
    }

    @Test func payloadAvailabilityGuardsFactoriesWithoutAnnotatingCases() throws {
        let (source, diagnostics) = try expand("@available(macOS 99, *) @Route func newer(id: Int) -> some View {}")
        #expect(source.contains("case `newer`(`id`: Int)"))
        #expect(!source.contains("@available"))
        #expect(source.contains("#available(macOS 99, *)"))
        #expect(diagnostics.isEmpty)
    }

    @Test func defaultsUseIsolatedConvenienceFactories() throws {
        let (source, diagnostics) = try expand("@Route func detail(id: Int = defaultID, title: String = defaultTitle) -> some View {}", access: "public")
        #expect(source.contains("case `detail`(`id`: Int, `title`: String)"))
        #expect(source.components(separatedBy: "public static func `detail`").count == 3)
        #expect(source.contains("@MainActor"))
        #expect(source.contains("__scaffoldingDefault_detail_0()"))
        #expect(source.contains("__scaffoldingDefault_detail_1()"))
        #expect(diagnostics.isEmpty)
    }

    @Test(arguments: ["@available(*, unavailable)", "@available(macOS, obsoleted: 27)", "@available(swift 6.2)"])
    func diagnosesUnsupportedAvailability(_ attribute: String) throws {
        let (_, diagnostics) = try expand("\(attribute) @Route func screen() -> some View {}")
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.contains("#if") == true)
    }

    @Test func preservesRouteDocumentationOnCaseAndDefaultFactory() throws {
        let (source, diagnostics) = try expand("""
        // Implementation note that should not become API documentation.
        /// Opens the selected record.
        ///
        /// - Parameter id: The record to edit.
        /// - Returns: An editor for the record.
        @available(macOS 27, *)
        @Route func detail(id: Int = 42) -> some View { Text("Private implementation") }
        """, access: "public")
        let declaration = try #require(Parser.parse(source: source).statements.first?.item.as(EnumDeclSyntax.self))
        let route = try #require(declaration.memberBlock.members.compactMap { $0.decl.as(EnumCaseDeclSyntax.self) }.first)
        let factory = try #require(declaration.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }.first { $0.name.text == "`detail`" })
        for documentation in [route.leadingTrivia.description, factory.leadingTrivia.description] {
            #expect(documentation.contains("Opens the selected record."))
            #expect(documentation.contains("- Parameter id: The record to edit."))
            #expect(documentation.contains("- Returns: An editor for the record."))
        }
        #expect(!source.contains("Implementation note"))
        #expect(!source.contains("Private implementation"))
        #expect(diagnostics.isEmpty)
    }

    @Test func preservesBlockDocumentationInsideConditionalRoutes() throws {
        let (source, diagnostics) = try expand("""
        #if os(macOS)
        /**
         Opens the library.

         Use this route to start browsing.
         */
        @Route func library() -> some View { EmptyView() }
        #endif
        """)
        #expect(source.contains("Opens the library."))
        #expect(source.contains("Use this route to start browsing."))
        #expect(source.contains("#if os(macOS)"))
        #expect(diagnostics.isEmpty)
    }

    @Test func undocumentedRoutesDoNotPublishImplementationBodies() throws {
        let (source, _) = try expand("@Route func home() -> some View { Text(\"Implementation detail\") }")
        #expect(source.contains("case `home`"))
        #expect(!source.contains("Implementation detail"))
        #expect(!source.contains("///"))
    }
}
