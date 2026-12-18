import HeavyFactorCore
import SwiftUI
import UniformTypeIdentifiers

/// Importa os CSVs exportados pelo Hevy (Perfil › Configurações › Exportar dados no Hevy):
/// workout_data.csv (treinos) e measurement_data.csv (peso, % de gordura e medidas). Pode escolher os dois de uma vez.
struct HevyImportView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var makeRoutines = true
    @State private var working = false
    @State private var report: [String] = []
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Label("No Hevy: Perfil › Configurações › Exportar e importar dados › Exportar treinos (e Exportar medidas). Salve os arquivos no Arquivos do iPhone.",
                      systemImage: "square.and.arrow.down")
                    .font(.subheadline)
                Toggle("Criar rotinas a partir dos treinos", isOn: $makeRoutines)
                Button {
                    picking = true
                } label: {
                    HStack {
                        Label("Escolher os arquivos CSV", systemImage: "doc.badge.plus")
                        Spacer()
                        if working { ProgressView() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .disabled(working)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text("Pode importar de novo quando quiser: treinos que já estão no app são atualizados, não duplicados. Exercícios do Hevy são casados com a biblioteca do app; os que não existem aqui viram exercícios seus.")
            }

            if !report.isEmpty {
                Section("Importado") {
                    ForEach(report, id: \.self) { Label($0, systemImage: "checkmark.circle").font(.subheadline) }
                }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Importar do Hevy")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("OK", systemImage: "checkmark") { dismiss() } }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText, .data],
                      allowsMultipleSelection: true) { result in
            guard case let .success(urls) = result else { return }
            Task { await importFiles(urls) }
        }
    }

    private func importFiles(_ urls: [URL]) async {
        working = true
        defer { working = false }
        error = nil
        let existing = store.exercisesById
        let parsed: HevyImport.Result
        do {
            parsed = try await Task.detached(priority: .userInitiated) { () throws -> HevyImport.Result in
                var total = HevyImport.Result()
                for url in urls {
                    let ok = url.startAccessingSecurityScopedResource()
                    defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    let text = try String(contentsOf: url, encoding: .utf8)
                    switch HevyImport.kind(of: text) {
                    case .workouts:
                        let r = HevyImport.workouts(from: text, existing: existing)
                        total.workouts += r.workouts
                        total.customExercises += r.customExercises
                        total.routines += r.routines
                        total.unmatched += r.unmatched
                    case .measurements:
                        total.measurements += HevyImport.measurements(from: text)
                    case .unknown:
                        throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "\(url.lastPathComponent) não parece um CSV do Hevy"])
                    }
                }
                total.measurements.sort { $0.date < $1.date }
                return total
            }.value
        } catch {
            self.error = error.localizedDescription
            return
        }
        let sum = store.importHevy(parsed, makeRoutines: makeRoutines)
        var lines: [String] = []
        if !parsed.workouts.isEmpty {
            let sets = parsed.workouts.reduce(0) { $0 + $1.completedSets }
            lines.append("\(sum.newWorkouts) treinos novos\(sum.updatedWorkouts > 0 ? " e \(sum.updatedWorkouts) atualizados" : "") (\(formatNumber(Double(sets))) séries)")
        }
        if sum.newRoutines > 0 { lines.append("\(sum.newRoutines) rotinas na pasta \"Hevy\"") }
        if !parsed.unmatched.isEmpty { lines.append("Exercícios criados: \(parsed.unmatched.joined(separator: ", "))") }
        if sum.weights > 0 { lines.append("\(sum.weights) pesagens") }
        if let bf = sum.bodyFat { lines.append("% de gordura do perfil: \(formatNumber(bf, digits: 1))%") }
        report = lines.isEmpty ? ["Nada novo para importar."] : lines
    }
}
