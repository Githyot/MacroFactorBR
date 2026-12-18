import SwiftUI

/// Lista só com os nomes e alças de arrastar: reordenar fica fácil mesmo com cartões grandes.
struct ReorderSheet: View {
    struct Item: Identifiable, Hashable {
        var id: String
        var title: String
        var subtitle: String?
    }

    var title: String
    @State var items: [Item]
    /// Recebe a nova ordem (ids) ao tocar em OK.
    var onDone: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.body.weight(.medium)).fitting(2, scale: 0.8)
                            if let s = item.subtitle { Text(s).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Segure e arraste pelas alças para mudar a ordem.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK", systemImage: "checkmark") {
                        onDone(items.map(\.id))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension Array where Element: Identifiable, Element.ID == String {
    /// Reordena seguindo a lista de ids (os que não estiverem nela vão para o fim).
    func ordered(by ids: [String]) -> [Element] {
        let pos = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        return enumerated().sorted { (pos[$0.element.id] ?? Int.max, $0.offset) < (pos[$1.element.id] ?? Int.max, $1.offset) }.map(\.element)
    }
}
