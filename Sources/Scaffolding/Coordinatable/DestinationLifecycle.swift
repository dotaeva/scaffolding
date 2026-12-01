import SwiftUI

/// Detaches every removed branch, then resumes its awaiting callers, deepest
/// and topmost first. Inspection and teardown never initialize dormant
/// containers.
@MainActor
func resolveDismissals(_ destinations: [Destination]) {
    for resolution in detachForResolution(destinations) { resolution.resolve() }
}

/// Detaches the branches under `destinations` and returns their resolution
/// states in the order they resolve: deepest and topmost first.
@MainActor
func detachForResolution(_ destinations: [Destination]) -> [Destination.ResolutionState] {
    var resolutions: [Destination.ResolutionState] = []
    var visited = Set<ObjectIdentifier>()

    func collect(_ destination: Destination, structural: Bool = false) {
        guard structural || !destination.resolution.didResolve else { return }
        resolutions.append(destination.resolution)
        guard let child = destination.coordinatable else { return }

        // A route may return an existing coordinator. Replacing its owning
        // destination must not tear down that same instance's new attachment.
        if !structural, let current = child._owningDestination(), current.id != destination.id {
            return
        }
        guard visited.insert(ObjectIdentifier(child)).inserted else { return }

        guard let storage = child._storage else { return }
        let removed = storage.entries
        storage.entries = []
        if !structural { storage.parent = nil }
        for destination in storage.structuralDestinations { collect(destination, structural: true) }
        for destination in removed { collect(destination) }
    }

    for destination in destinations { collect(destination) }
    return resolutions.reversed()
}
