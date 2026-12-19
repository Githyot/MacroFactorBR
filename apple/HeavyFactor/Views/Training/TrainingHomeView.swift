import HeavyFactorCore
import SwiftUI

/// Aba "Treino": começar treino vazio, rotinas (agrupadas por pasta) e programas prontos.
struct TrainingHomeView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: Routine?
    @State private var showPrograms = false
    @State private var showHevy = false
    @State private var confirmReplace: Workout?
    @State private var showHidden = false
    @State private var reorderingRoutines = false
    /// Pastas recolhidas (guardadas no aparelho).
    @AppStorage("collapsedRoutineFolders") private var collapsedRaw = ""
    /// Pastas que seguem em sequência (próxima rotina primeiro; a feita desce para o fim).
    @AppStorage("cycleRoutineFolders") private var cycleRaw = ""
    @State private var showRules = false
    @State private var showSettings = false
    @State private var reorderFolder: String?
    @State private var renamingFolder: String?
    @State private var folderName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.gap) {
                    quickStart
                    let all = store.sortedRoutines
                    let visible = all.filter { $0.hidden != true }
                    let favorites = visible.filter { $0.favorite == true }
                    let hidden = all.filter { $0.hidden == true }
                    let groups = Dictionary(grouping: visible.filter { $0.favorite != true }) { $0.folder ?? "Minhas rotinas" }
                    if all.isEmpty {
                        emptyState
                    }
                    if !favorites.isEmpty {
                        folderSection("Favoritas", favorites, icon: "star.fill")
                    }
                    ForEach(groups.keys.sorted(), id: \.self) { folder in
                        folderSection(folder, arranged(folder, groups[folder]!), icon: "folder")
                    }
                    if !hidden.isEmpty {
                        Button {
                            withAnimation(.snappy) { showHidden.toggle() }
                        } label: {
                            Label(showHidden ? "Esconder rotinas ocultas" : "Mostrar rotinas ocultas (\(hidden.count))",
                                  systemImage: showHidden ? "eye.slash" : "eye")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .padding(.top, 4)
                        if showHidden {
                            AdaptiveGrid(minColumnWidth: 160) {
                                ForEach(hidden) { routineCard($0).opacity(0.6) }
                            }
                        }
                    }
                }
                .padding(Layout.margin)
            }
            .screenBackground()
            .navigationTitle("Treino")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { ModeMenu() }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Nova rotina", systemImage: "plus") { editing = Routine(name: "") }
                        Button("Reordenar rotinas", systemImage: "arrow.up.arrow.down") { reorderingRoutines = true }
                            .disabled(store.sortedRoutines.count < 2)
                        Button("Programas prontos", systemImage: "books.vertical") { showPrograms = true }
                        Button("Importar do Hevy", systemImage: "square.and.arrow.down.on.square") { showHevy = true }
                        Button("Regras do treino", systemImage: "list.bullet.clipboard") { showRules = true }
                        Button("Configurações do treino", systemImage: "gearshape") { showSettings = true }
                    } label: { Label("Adicionar", systemImage: "plus") }
                }
            }
            .alert("Renomear pasta", isPresented: Binding(get: { renamingFolder != nil }, set: { if !$0 { renamingFolder = nil } })) {
                TextField("Nome da pasta", text: $folderName)
                Button("Cancelar", role: .cancel) { renamingFolder = nil }
                Button("Salvar") {
                    if let old = renamingFolder { renameFolder(old, to: folderName) }
                    renamingFolder = nil
                }
            }
            .sheet(item: $editing) { r in
                NavigationStack { RoutineEditorView(routine: r) }
            }
            .sheet(isPresented: $reorderingRoutines) {
                ReorderSheet(title: "Ordem das rotinas",
                             items: store.sortedRoutines.filter { $0.hidden != true }.map {
                                 ReorderSheet.Item(id: $0.id, title: $0.name.isEmpty ? "Sem nome" : $0.name,
                                                   subtitle: $0.favorite == true ? "Favorita" : ($0.folder ?? "Minhas rotinas"))
                             }) { ids in
                    store.reorderRoutines(ids)
                }
            }
            .sheet(item: Binding(get: { reorderFolder.map { FolderRef(name: $0) } }, set: { reorderFolder = $0?.name })) { f in
                ReorderSheet(title: f.name,
                             items: baseOrder(f.name).map { ReorderSheet.Item(id: $0.id, title: $0.name.isEmpty ? "Sem nome" : $0.name,
                                                                                 subtitle: $0.outOfCycle == true ? "Fora da sequência" : nil) }) { ids in
                    withAnimation(.snappy) { store.reorderRoutines(ids) }
                }
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack {
                    WorkoutSettingsView()
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { showSettings = false } } }
                }
            }
            .sheet(isPresented: $showRules) {
                NavigationStack { TrainingRulesView() }
            }
            .sheet(isPresented: $showPrograms) {
                NavigationStack { ProgramsView() }
            }
            .sheet(isPresented: $showHevy) {
                NavigationStack { HevyImportView() }
            }
            .confirmationDialog("Já existe um treino em andamento. Descartar e começar outro?",
                                isPresented: Binding(get: { confirmReplace != nil }, set: { if !$0 { confirmReplace = nil } }),
                                titleVisibility: .visible) {
                Button("Descartar e começar", role: .destructive) {
                    if let w = confirmReplace { store.startWorkout(w) }
                    confirmReplace = nil
                }
            }
        }
    }

    private var quickStart: some View {
        Button {
            start(Workout(name: "Treino livre"))
        } label: {
            Label("Começar treino vazio", systemImage: "play.fill")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.glassProminent)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Monte sua primeira rotina").font(.headline)
            Text("Crie uma rotina com seus exercícios ou comece por um programa pronto de hipertrofia (full body, superior/inferior, PPL…).")
                .font(.subheadline).foregroundStyle(.secondary)
            Grid(horizontalSpacing: Layout.gap) {
                GridRow {
                    Button("Nova rotina", systemImage: "plus") { editing = Routine(name: "") }
                        .buttonStyle(.glass).frame(maxWidth: .infinity)
                    Button("Programas", systemImage: "books.vertical") { showPrograms = true }
                        .buttonStyle(.glass).frame(maxWidth: .infinity)
                }
            }
            .fitting(1, scale: 0.7)
        }
        .glassCard()
    }

    private var collapsed: Set<String> { Set(collapsedRaw.split(separator: "\n").map(String.init)) }

    private func toggleFolder(_ name: String) {
        var c = collapsed
        if c.contains(name) { c.remove(name) } else { c.insert(name) }
        collapsedRaw = c.sorted().joined(separator: "\n")
    }

    private var cycleFolders: Set<String> { Set(cycleRaw.split(separator: "\n").map(String.init)) }

    private func setCycle(_ name: String, _ on: Bool) {
        var c = cycleFolders
        if on { c.insert(name) } else { c.remove(name) }
        cycleRaw = c.sorted().joined(separator: "\n")
    }

    /// Numa pasta em sequência, começa pela próxima rotina; as que estão fora do ciclo ficam no fim.
    private func arranged(_ folder: String, _ routines: [Routine]) -> [Routine] {
        guard cycleFolders.contains(folder) else { return routines }
        let inCycle = routines.filter { $0.outOfCycle != true }
        return RoutineCycle.rotated(inCycle, history: store.state.workouts) + routines.filter { $0.outOfCycle == true }
    }

    private func nextInCycle(_ r: Routine) -> Bool {
        guard r.favorite != true, r.hidden != true, r.outOfCycle != true else { return false }
        let folder = r.folder ?? "Minhas rotinas"
        guard cycleFolders.contains(folder) else { return false }
        let siblings = store.sortedRoutines.filter { ($0.folder ?? "Minhas rotinas") == folder && $0.hidden != true && $0.favorite != true }
        return arranged(folder, siblings).first?.id == r.id
    }

    /// Rotinas da pasta na ordem escolhida (sem girar pela sequência).
    private func baseOrder(_ folder: String) -> [Routine] {
        store.sortedRoutines.filter { ($0.folder ?? "Minhas rotinas") == folder && $0.hidden != true && $0.favorite != true }
    }

    private func move(_ draggedId: String, before target: Routine, folder: String) -> Bool {
        var list = baseOrder(folder).map(\.id)
        guard draggedId != target.id, let from = list.firstIndex(of: draggedId) else { return false }
        list.remove(at: from)
        let to = list.firstIndex(of: target.id) ?? list.count
        list.insert(draggedId, at: to)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.snappy) { store.reorderRoutines(list) }
        return true
    }

    private func renameFolder(_ old: String, to new: String) {
        let name = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != old else { return }
        withAnimation(.snappy) { store.renameRoutineFolder(old == "Minhas rotinas" ? nil : old, to: name) }
        if cycleFolders.contains(old) { setCycle(old, false); setCycle(name, true) }
        if collapsed.contains(old) { toggleFolder(old); toggleFolder(name) }
    }

    /// Pasta que recolhe ao tocar no título.
    @ViewBuilder
    private func folderSection(_ name: String, _ routines: [Routine], icon: String) -> some View {
        let isCollapsed = collapsed.contains(name)
        Button {
            withAnimation(.snappy) { toggleFolder(name) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(icon == "star.fill" ? .yellow : .secondary)
                Text(name).font(.title3.bold()).fitting()
                Spacer(minLength: 8)
                Text("\(routines.count)").foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "chevron.down")
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if icon == "folder" {
                Menu {
                    Button("Renomear pasta", systemImage: "pencil") { folderName = name; renamingFolder = name }
                    Button("Reordenar rotinas da pasta", systemImage: "arrow.up.arrow.down") { reorderFolder = name }
                    Toggle(isOn: Binding(get: { cycleFolders.contains(name) }, set: { on in withAnimation(.snappy) { setCycle(name, on) } })) {
                        Label("Seguir em sequência", systemImage: "arrow.triangle.2.circlepath")
                    }
                    if cycleFolders.contains(name) {
                        Text("A próxima rotina fica em primeiro. Ao concluir, ela desce para o fim. A ordem vem de \"Reordenar rotinas\".")
                    }
                } label: {
                    Image(systemName: cycleFolders.contains(name) ? "arrow.triangle.2.circlepath.circle.fill" : "ellipsis.circle")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                        .contentShape(.rect)
                }
                .padding(.trailing, 56)
            }
        }
        .padding(.top, 6)
        .accessibilityHint(isCollapsed ? "Mostra as rotinas" : "Recolhe as rotinas")
        if !isCollapsed {
            AdaptiveGrid(minColumnWidth: 160) {
                ForEach(routines) { r in
                    routineCard(r)
                        // Segure e arraste um cartão sobre outro da mesma pasta para mudar a ordem.
                        .draggable(r.id) { Text(r.name).padding(10).glassEffect() }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let dragged = ids.first, icon == "folder" else { return false }
                            return move(dragged, before: r, folder: name)
                        }
                }
            }
        }
    }

    private func setFlag(_ r: Routine, favorite: Bool? = nil, hidden: Bool? = nil) {
        var copy = r
        if let favorite { copy.favorite = favorite ? true : nil }
        if let hidden {
            copy.hidden = hidden ? true : nil
            if hidden { copy.favorite = nil }
        }
        withAnimation(.snappy) { store.saveRoutine(copy) }
    }

    private func routineCard(_ r: Routine) -> some View {
        let names = r.exercises.prefix(4).compactMap { store.exercisesById[$0.exerciseId]?.name }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                if r.favorite == true {
                    Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow).padding(.top, 3)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if nextInCycle(r) {
                        Label("Próximo", systemImage: "arrow.forward.circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.tint)
                    }
                    Text(r.name.isEmpty ? "Sem nome" : r.name).font(.headline).fitting(2, scale: 0.8)
                }
                Spacer(minLength: 4)
                Menu {
                    if r.hidden != true {
                        if r.favorite == true {
                            Button("Tirar das favoritas", systemImage: "star.slash") { setFlag(r, favorite: false) }
                        } else {
                            Button("Favoritar", systemImage: "star") { setFlag(r, favorite: true) }
                        }
                    }
                    if r.hidden == true {
                        Button("Mostrar na lista", systemImage: "eye") { setFlag(r, hidden: false) }
                    } else {
                        Button("Esconder", systemImage: "eye.slash") { setFlag(r, hidden: true) }
                    }
                    if cycleFolders.contains(r.folder ?? "Minhas rotinas"), r.hidden != true, r.favorite != true {
                        if r.outOfCycle == true {
                            Button("Pôr na sequência", systemImage: "arrow.triangle.2.circlepath") {
                                var c = r; c.outOfCycle = nil; withAnimation(.snappy) { store.saveRoutine(c) }
                            }
                        } else {
                            Button("Tirar da sequência", systemImage: "minus.circle") {
                                var c = r; c.outOfCycle = true; withAnimation(.snappy) { store.saveRoutine(c) }
                            }
                        }
                    }
                    Button("Editar", systemImage: "pencil") { editing = r }
                    Button("Apagar", systemImage: "trash", role: .destructive) { store.deleteRoutine(r.id) }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 32, height: 32).contentShape(.rect)
                }
            }
            Text(names.joined(separator: ", ") + (r.exercises.count > 4 ? "…" : ""))
                .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
            Button {
                start(TrainingMath.workout(from: r, history: store.state.workouts, exercises: store.exercisesById))
            } label: {
                Label("Começar", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(r.exercises.isEmpty)
        }
        .glassCard(padding: 14)
    }

    private func start(_ w: Workout) {
        if store.state.activeWorkout != nil { confirmReplace = w } else { store.startWorkout(w) }
    }
}

/// Seletor de modo (Dieta | Treino), no canto de cima das telas principais.
struct ModeMenu: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Menu {
            Picker("Modo", selection: Binding(get: { store.state.appMode }, set: { store.setMode($0) })) {
                Label("Dieta", systemImage: "fork.knife").tag(AppMode.dieta)
                Label("Treino", systemImage: "dumbbell").tag(AppMode.treino)
            }
        } label: {
            Label(store.state.appMode == .dieta ? "Dieta" : "Treino",
                  systemImage: store.state.appMode == .dieta ? "fork.knife" : "dumbbell")
                .labelStyle(.titleAndIcon)
        }
    }
}

/// Programas prontos: adiciona as rotinas numa pasta com o nome do programa.
struct ProgramsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var added: Set<String> = []

    var body: some View {
        List(TrainingLibrary.programs) { p in
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(p.name).font(.headline)
                    Text("\(p.daysPerWeek) dias por semana · \(p.levelLabel)").font(.caption).foregroundStyle(.secondary)
                    Text(p.description).font(.subheadline)
                    Text(p.routines.map(\.name).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
                Button(added.contains(p.id) ? "Adicionado" : "Adicionar às minhas rotinas",
                       systemImage: added.contains(p.id) ? "checkmark" : "plus") {
                    store.addProgram(p)
                    added.insert(p.id)
                }
                .disabled(added.contains(p.id))
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Programas")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("OK", systemImage: "checkmark") { dismiss() } }
        }
    }
}

/// Editor de rotina: nome, pasta e exercícios com séries, faixa de repetições e descanso.
struct RoutineEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var routine: Routine
    @State private var picking = false
    @State private var reordering = false

    var body: some View {
        Form {
            Section {
                TextField("Nome da rotina (ex.: Peito e tríceps)", text: $routine.name)
                TextField("Pasta (opcional)", text: Binding($routine.folder, default: ""))
            }
            Section {
                ForEach($routine.exercises) { $re in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.exercisesById[re.exerciseId]?.name ?? re.exerciseId).font(.headline).fitting(2, scale: 0.8)
                        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                            GridRow {
                                Text("Séries").foregroundStyle(.secondary)
                                Stepper("\(re.sets)", value: $re.sets, in: 1...10)
                            }
                            GridRow {
                                Text("Reps").foregroundStyle(.secondary)
                                Stepper("\(re.repRange[0])–\(re.repRange[1])", onIncrement: {
                                    re.repRange = [min(re.repRange[0] + 1, 30), min(re.repRange[1] + 1, 40)]
                                }, onDecrement: {
                                    re.repRange = [max(re.repRange[0] - 1, 1), max(re.repRange[1] - 1, 2)]
                                })
                            }
                            GridRow {
                                Text("Descanso").foregroundStyle(.secondary)
                                Stepper(restLabel(re.restSec), value: $re.restSec, in: 0...600, step: 15)
                            }
                        }
                        .font(.subheadline)
                        .fitting(1, scale: 0.7)
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { routine.exercises.remove(atOffsets: $0) }
                .onMove { routine.exercises.move(fromOffsets: $0, toOffset: $1) }
                Button("Adicionar exercício", systemImage: "plus") { picking = true }
            } header: {
                HStack {
                    Text("Exercícios")
                    Spacer()
                    if routine.exercises.count > 1 {
                        Button("Reordenar", systemImage: "arrow.up.arrow.down") { reordering = true }
                            .font(.subheadline)
                            .textCase(nil)
                    }
                }
            }
        }
        .sheet(isPresented: $reordering) {
            ReorderSheet(title: "Ordem dos exercícios",
                         items: routine.exercises.map { e in
                             ReorderSheet.Item(id: e.id, title: store.exercisesById[e.exerciseId]?.name ?? e.exerciseId,
                                               subtitle: "\(e.sets) séries")
                         }) { ids in
                routine.exercises = routine.exercises.ordered(by: ids)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(routine.name.isEmpty ? "Nova rotina" : routine.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Salvar", systemImage: "checkmark") {
                    store.saveRoutine(routine)
                    dismiss()
                }
                .disabled(routine.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .sheet(isPresented: $picking) {
            NavigationStack {
                ExercisePickerView { ids in
                    routine.exercises += ids.map { RoutineExercise(exerciseId: $0) }
                }
            }
        }
    }
}

func restLabel(_ sec: Int) -> String {
    sec == 0 ? "sem descanso" : sec % 60 == 0 ? "\(sec / 60) min" : sec > 60 ? "\(sec / 60) min \(sec % 60) s" : "\(sec) s"
}

private struct FolderRef: Identifiable {
    var name: String
    var id: String { name }
}
