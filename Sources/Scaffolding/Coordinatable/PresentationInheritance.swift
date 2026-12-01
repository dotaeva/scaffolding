import SwiftUI

@MainActor
extension Coordinatable {
    /// Attaches a child without materializing any of its dormant destinations.
    /// Existing structural children adopt the new host's navigation context.
    func attach(to owner: any Coordinatable, navigationLayer: Bool, presentation: PresentationType?) {
        _storage?.parent = owner
        updateNavigationContext(navigationLayer: navigationLayer, presentation: presentation)
    }

    func inheritPresentation(_ type: PresentationType) {
        updateNavigationContext(navigationLayer: hasLayerNavigationCoordinatable, presentation: type)
    }

    func updateNavigationContext(navigationLayer: Bool, presentation: PresentationType?) {
        var visited = Set<ObjectIdentifier>()

        func visit(_ coordinator: any Coordinatable, layer: Bool) {
            guard visited.insert(ObjectIdentifier(coordinator)).inserted,
                  let storage = coordinator._storage else { return }
            storage.hasLayerNavigationCoordinator = layer
            storage.presentedAs = presentation
            let childLayer = storage.structuralNavigationLayer(inherited: layer)
            storage.updateStructure { original in
                var destination = original
                destination.renewDismissalIfResolved()
                destination.pushType = presentation
                if let child = destination.coordinatable {
                    visit(child, layer: childLayer)
                }
                return destination
            }
        }
        visit(self, layer: navigationLayer)
    }
}
