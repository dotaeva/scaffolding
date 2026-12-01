//
//  RouteMacro.swift
//  Scaffolding
//

import SwiftSyntax
import SwiftSyntaxMacros

/// A marker read by ``ScaffoldableMacro``; it adds nothing itself.
public struct RouteMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        return []
    }
}
