// swift-tools-version: 6.2

import CompilerPluginSupport
import Foundation
import PackageDescription

// The DocC plugin is only needed to build the documentation site, so it is
// resolved on request instead of for every consumer:
//
//     SCAFFOLDING_BUILD_DOCS=1 swift package generate-documentation --target Scaffolding
let buildsDocumentation = ProcessInfo.processInfo.environment["SCAFFOLDING_BUILD_DOCS"] != nil

let package = Package(
    name: "Scaffolding",
    platforms: [.macOS(.v15), .iOS(.v18), .tvOS(.v18), .watchOS(.v11), .macCatalyst(.v18)],
    products: [
        .library(
            name: "Scaffolding",
            targets: ["Scaffolding"]
        ),
        // Test-only helpers for asserting on coordinators. Link this from a
        // test target, never from an app target — it imports Swift Testing.
        .library(
            name: "ScaffoldingTesting",
            targets: ["ScaffoldingTesting"]
        ),
    ],
    dependencies: [
        // Every major from 600 on builds the macro, so consumers whose other
        // macro packages need a newer swift-syntax still resolve.
        .package(url: "https://github.com/swiftlang/swift-syntax", "600.0.1"..<"605.0.0"),
    ] + (buildsDocumentation
        ? [.package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.4.5")]
        : []),
    targets: [
        .macro(
            name: "ScaffoldingMacros",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax")
            ]
        ),

        .target(name: "Scaffolding", dependencies: ["ScaffoldingMacros"]),

        .target(name: "ScaffoldingTesting", dependencies: ["Scaffolding"]),

        .testTarget(
            name: "ScaffoldingMacrosTests",
            dependencies: [
                "ScaffoldingMacros",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftBasicFormat", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "ScaffoldingTests",
            dependencies: ["Scaffolding", "ScaffoldingTesting"]
        ),
        // New Xcode app targets default to main-actor isolation. This target
        // compiles and runs coordinators the way such a module does.
        .testTarget(
            name: "ScaffoldingDefaultIsolationTests",
            dependencies: ["Scaffolding", "ScaffoldingTesting"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
