import SwiftUI
import Scaffolding

struct TagPickerView: View {
    @Environment(TagPickerCoordinator.self) private var coordinator

    var body: some View {
        List {
            Section {
                ForEach(coordinator.tags, id: \.self) { tag in
                    Button { coordinator.toggle(tag) } label: {
                        HStack {
                            Text(tag)
                                .foregroundStyle(.primary)
                            Spacer()
                            if coordinator.selected.contains(tag) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } footer: {
                Text("Selecting returns the tags to the awaiting presenter "
                     + "with dismissCoordinator(returning:).")
            }
        }
        .navigationTitle("Tags")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { coordinator.cancel() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { coordinator.confirm() }
            }
        }
    }
}
