import SwiftUI
import Scaffolding

/// The only screen layout in the example: a title and a list of buttons.
struct Screen<Buttons: View>: View {
    let title: String
    @ViewBuilder var buttons: Buttons

    @Environment(\.destination) private var destination

    var body: some View {
        List {
            buttons
            Section("This screen") {
                LabeledContent("routeType", value: "\(destination.routeType)")
                LabeledContent("presentationType", value: "\(destination.presentationType)")
            }
        }
        .navigationTitle(title)
    }
}
