import Testing
import Scaffolding

/// The routing value types carry no actor isolation, so models and
/// background code can store, send, and compare them.
@Suite("Routing value types off the main actor")
struct RoutingValueTypeTests {
    @Test func valueTypesAreUsableFromADetachedTask() async {
        let facts = await Task.detached {
            (
                sheetIsModal: DestinationType.sheet.isModal,
                pushIsModal: DestinationType.push.isModal,
                presentation: PresentationType.fullScreenCover,
                stylesDiffer: ModalPresentationType.sheet != .fullScreenCover,
                role: HierarchyRole.tab(index: 1, isSelected: true)
            )
        }.value

        #expect(facts.sheetIsModal)
        #expect(!facts.pushIsModal)
        #expect(facts.presentation == .fullScreenCover)
        #expect(facts.stylesDiffer)
        #expect(facts.role.isTab)
    }
}
