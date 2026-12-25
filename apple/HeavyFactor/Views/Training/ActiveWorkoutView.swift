import HeavyFactorCore
import SwiftUI
import UserNotifications

/// Treino em andamento (tela cheia): grade de séries por exercício, descanso e conclusão.
struct ActiveWorkoutView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var restEnd: Date?
    @State private var restTotal = 0
    @State private var recordToast: String?
    @State private var confirmDiscard = false
    @State private var summary: Workout?
    @State private var plateTarget: Double?
    @State private var reordering = false

    var body: some View {
        NavigationStack {
            Group {
                if let w = store.state.activeWorkout {
                    content(w)
                } else if let summary {
                    WorkoutSummaryView(workout: summary) { dismiss() }
                } else {
                    Color.clear.onAppear { dismiss() }
                }
            }
            .screenBackground()
        }
    }

    private func content(_ w: Workout) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                header(w)
                ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, e in
                    ExerciseSetsCard(index: i, item: e, workout: w, onSetDone: startRest, onPlates: { plateTarget = $0 },
                                     onRecord: showRecord)
                }
                Grid(horizontalSpacing: Layout.gap) {
                    GridRow {
                        Button("Adicionar exercício", systemImage: "plus") { picking = true }
                            .buttonStyle(.glass)
                            .frame(maxWidth: .infinity)
                        Button("Reordenar", systemImage: "arrow.up.arrow.down") { reordering = true }
                            .buttonStyle(.glass)
                            .frame(maxWidth: .infinity)
                            .disabled(w.exercises.count < 2)
                    }
                }
                .fitting(1, scale: 0.7)
                Button("Descartar treino", systemImage: "trash", role: .destructive) { confirmDiscard = true }
                    .buttonStyle(.glass)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 80)
            }
            .padding(Layout.margin)
        }
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .top) {
            if let recordToast {
                Label(recordToast, systemImage: "trophy.fill")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glassEffect(.regular.tint(.yellow.opacity(0.4)), in: .capsule)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let restEnd {
                RestTimerBar(end: restEnd, total: restTotal) { self.restEnd = $0 }
                    .padding(.horizontal, Layout.margin)
                    .padding(.bottom, 8)
            }
        }
        .navigationTitle(w.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Minimizar", systemImage: "chevron.down") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Opções", systemImage: "ellipsis") {
                    Button("Reordenar exercícios", systemImage: "arrow.up.arrow.down") { reordering = true }
                        .disabled(w.exercises.count < 2)
                    Button("Descartar treino", systemImage: "trash", role: .destructive) { confirmDiscard = true }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Concluir", systemImage: "checkmark") { finish() }
                    .buttonStyle(.glassProminent)
            }
        }
        .sheet(isPresented: $picking) {
            NavigationStack {
                ExercisePickerView { ids in
                    store.updateActiveWorkout { w in
                        for id in ids {
                            let prev = TrainingMath.previousSets(store.state.workouts, exerciseId: id).filter { $0.type != .warmup }
                            let sets = (0..<max(3, min(prev.count, 6))).map { i in
                                WorkoutSet(weightKg: i < prev.count ? prev[i].weightKg : prev.last?.weightKg)
                            }
                            w.exercises.append(WorkoutExercise(exerciseId: id, sets: sets, restSec: WorkoutPrefs.restSeconds(for: store.exercisesById[id])))
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $reordering) {
            ReorderSheet(title: "Ordem dos exercícios",
                         items: w.exercises.map { e in
                             ReorderSheet.Item(id: e.id, title: store.exercisesById[e.exerciseId]?.name ?? e.exerciseId,
                                               subtitle: "\(e.sets.count) séries")
                         }) { ids in
                store.updateActiveWorkout { $0.exercises = $0.exercises.ordered(by: ids) }
            }
        }
        .onChange(of: restEnd) { _, end in
            WorkoutLiveActivity.shared.setRest(end: end, total: restTotal, store: store)
        }
        .sheet(item: Binding(get: { plateTarget.map { PlateTarget(kg: $0) } }, set: { plateTarget = $0?.kg })) { t in
            PlateCalculatorView(targetKg: t.kg).presentationDetents([.medium])
        }
        .confirmationDialog("Descartar este treino? Nada será salvo.", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) {
                store.discardWorkout()
                cancelRestNotification()
                WorkoutLiveActivity.shared.end()
                dismiss()
            }
        }
    }

    private func header(_ w: Workout) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let elapsed = Int(ctx.date.timeIntervalSince(w.startDate))
            Grid(horizontalSpacing: Layout.gap) {
                GridRow {
                    stat("Duração", String(format: "%d:%02d:%02d", elapsed / 3600, elapsed / 60 % 60, elapsed % 60))
                    stat("Volume", "\(formatNumber(w.volume)) kg")
                    stat("Séries", "\(w.completedSets)")
                }
            }
            .glassCard(padding: 14)
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline).monospacedDigit()
        }
        .fitting(1, scale: 0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func showRecord(_ text: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.snappy) { recordToast = text }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.snappy) { if recordToast == text { recordToast = nil } }
        }
    }

    private func startRest(_ seconds: Int) {
        guard seconds > 0 else { return }
        restTotal = seconds
        restEnd = .now.addingTimeInterval(TimeInterval(seconds))
        scheduleRestNotification(seconds)
    }

    private func finish() {
        cancelRestNotification()
        restEnd = nil
        guard let done = store.finishWorkout() else {
            dismiss()
            return
        }
        summary = done
        if store.state.workoutsToHealth, store.state.healthSync {
            // Manda este treino (e algum que tenha ficado para trás) ao Apple Saúde, como o Hevy faz.
            Task { await health.sendWorkouts(from: store) }
        }
    }
}

private struct PlateTarget: Identifiable {
    var kg: Double
    var id: Double { kg }
}

// MARK: - Cartão de exercício com a grade de séries

struct ExerciseSetsCard: View {
    @Environment(AppStore.self) private var store
    var index: Int
    var item: WorkoutExercise
    var workout: Workout
    var onSetDone: (Int) -> Void
    var onPlates: (Double) -> Void
    var onRecord: (String) -> Void = { _ in }

    private var exercise: Exercise? { store.exercisesById[item.exerciseId] }

    /// Meta desta sessão pela dupla progressão (carga e reps de cada série).
    private var plan: ProgressionPlan? {
        guard let ex = exercise, ex.kind == .weight_reps else { return nil }
        let n = item.sets.filter { $0.type != .warmup }.count
        return TrainingMath.plan(ex, history: store.state.workouts, setCount: n, repRange: item.range, before: workout.startedAt)
    }

    /// Meta da série `si` (as de aquecimento não têm meta).
    private func target(_ si: Int, _ plan: ProgressionPlan?) -> SetRow.Target? {
        guard let plan, item.sets.indices.contains(si), item.sets[si].type != .warmup else { return nil }
        let k = item.sets.prefix(si).filter { $0.type != .warmup }.count
        return SetRow.Target(weightKg: plan.weightKg, reps: k < plan.reps.count ? plan.reps[k] : plan.reps.last)
    }

    var body: some View {
        let previous = TrainingMath.previousSets(store.state.workouts, exerciseId: item.exerciseId, before: workout.startedAt)
        let kind = exercise?.kind ?? .weight_reps
        let currentPlan = plan
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let exercise {
                    NavigationLink { ExerciseDetailView(exercise: exercise) } label: {
                        HStack(spacing: 10) {
                            ExerciseThumb(exercise: exercise, size: 40)
                            Text(exercise.name).font(.headline).foregroundStyle(Color.accentColor).fitting(2, scale: 0.8)
                        }
                    }
                }
                Spacer(minLength: 4)
                menu
            }
            if item.supersetId != nil {
                Label("Superset com o próximo", systemImage: "link").font(.caption).foregroundStyle(.purple)
            }
            if let currentPlan {
                PlanCard(plan: currentPlan)
            }
            // Toque para mudar o descanso deste exercício (como no Hevy).
            Menu {
                Picker("Descanso", selection: Binding(
                    get: { item.restSec },
                    set: { v in store.updateActiveWorkout { $0.exercises[index].restSec = v } }
                )) {
                    ForEach([0, 30, 45, 60, 75, 90, 105, 120, 150, 180, 240, 300], id: \.self) { s in
                        Text(s == 0 ? "Desligado" : restLabel(s)).tag(s)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                    Text("Descanso: \(item.restSec == 0 ? "desligado" : restLabel(item.restSec))")
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.tint)
                .padding(.vertical, 4)
                .contentShape(.rect)
            }
            .accessibilityHint("Muda o tempo de descanso deste exercício")

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Text("Série")
                    Text("Anterior")
                    Text(kind == .duration ? "seg" : kind == .bodyweight_reps ? "+kg" : "kg")
                    Text(kind == .duration ? "" : "Reps")
                    if WorkoutPrefs.bool(WorkoutPrefs.rpe, default: true) { Text("RPE") }
                    Image(systemName: "checkmark")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                ForEach(Array(item.sets.enumerated()), id: \.offset) { si, set in
                    SetRow(exerciseIndex: index, setIndex: si, set: set, kind: kind,
                           number: item.sets.prefix(si + 1).filter { $0.type == .normal }.count,
                           previous: si < previous.count ? previous[si] : nil,
                           target: target(si, currentPlan),
                           onDone: {
                               onSetDone(item.restSec)
                               checkRecord(si)
                           })
                }
            }

            Button("Adicionar série", systemImage: "plus") {
                store.updateActiveWorkout { w in
                    let last = w.exercises[index].sets.last
                    w.exercises[index].sets.append(WorkoutSet(weightKg: last?.weightKg, reps: last?.reps))
                }
            }
            .buttonStyle(.glass)
            .frame(maxWidth: .infinity)
        }
        .glassCard(padding: 14)
    }

    /// "Aviso de recorde na hora": compara a série marcada com os recordes dos treinos anteriores.
    private func checkRecord(_ si: Int) {
        guard WorkoutPrefs.bool(WorkoutPrefs.livePR, default: true),
              let w = store.state.activeWorkout, w.exercises.indices.contains(index),
              w.exercises[index].sets.indices.contains(si) else { return }
        let set = w.exercises[index].sets[si]
        guard set.isWorking, let kg = set.weightKg, kg > 0, let reps = set.reps, reps > 0 else { return }
        let past = TrainingMath.personalRecords(store.finishedWorkouts, exerciseId: item.exerciseId)
        guard past.heaviestKg > 0 else { return }
        // Outras séries já feitas neste treino também contam como "a bater".
        let others = w.exercises[index].sets.enumerated().filter { $0.offset != si && $0.element.isWorking }.map(\.element)
        let now = TrainingMath.records(others, base: past)
        let e1rm = TrainingMath.estimate1RM(weightKg: kg, reps: reps)
        let name = store.exercisesById[item.exerciseId]?.name ?? ""
        if kg > now.heaviestKg {
            onRecord("Recorde de carga: \(formatNumber(kg, digits: 1)) kg · \(name)")
        } else if e1rm > now.best1RM + 0.01 {
            onRecord("Recorde de 1RM estimado: \(formatNumber(e1rm, digits: 1)) kg · \(name)")
        }
    }

    private var menu: some View {
        Menu {
            if WorkoutPrefs.bool(WorkoutPrefs.plateCalc, default: true) {
                Button("Calculadora de anilhas", systemImage: "circle.grid.2x1") {
                    onPlates(item.sets.last(where: { ($0.weightKg ?? 0) > 0 })?.weightKg ?? 60)
                }
            }
            Menu("Descanso", systemImage: "timer") {
                ForEach([0, 60, 90, 120, 150, 180, 240], id: \.self) { s in
                    Button(restLabel(s)) { store.updateActiveWorkout { $0.exercises[index].restSec = s } }
                }
            }
            Button(item.supersetId == nil ? "Superset com o próximo" : "Desfazer superset", systemImage: "link") {
                store.updateActiveWorkout { w in
                    if w.exercises[index].supersetId != nil {
                        let id = w.exercises[index].supersetId
                        for j in w.exercises.indices where w.exercises[j].supersetId == id { w.exercises[j].supersetId = nil }
                    } else if index + 1 < w.exercises.count {
                        let id = w.exercises[index + 1].supersetId ?? UUID().uuidString
                        w.exercises[index].supersetId = id
                        w.exercises[index + 1].supersetId = id
                    }
                }
            }
            Button("Mover para cima", systemImage: "arrow.up") { move(-1) }.disabled(index == 0)
            Button("Mover para baixo", systemImage: "arrow.down") { move(1) }
            Button("Remover exercício", systemImage: "trash", role: .destructive) {
                store.updateActiveWorkout { $0.exercises.remove(at: index) }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 36, height: 36).contentShape(.rect)
        }
    }

    private func move(_ d: Int) {
        store.updateActiveWorkout { w in
            let j = index + d
            guard j >= 0, j < w.exercises.count else { return }
            w.exercises.swapAt(index, j)
        }
    }
}

/// Uma linha da grade: tipo/número, anterior, carga, repetições e o ✓.
struct SetRow: View {
    @Environment(AppStore.self) private var store
    var exerciseIndex: Int
    var setIndex: Int
    var set: WorkoutSet
    var kind: ExerciseKind
    var number: Int
    var previous: WorkoutSet?
    var target: Target? = nil
    var onDone: () -> Void

    struct Target {
        var weightKg: Double?
        var reps: Int?
    }

    private func rpeLabel(_ v: Double) -> String {
        let reserve: String
        switch v {
        case 10: reserve = "falha"
        case 9.5: reserve = "talvez mais 1"
        case 9: reserve = "sobrava 1"
        case 8.5: reserve = "sobravam 1–2"
        case 8: reserve = "sobravam 2"
        case 7.5: reserve = "sobravam 2–3"
        case 7: reserve = "sobravam 3"
        default: reserve = "sobravam 4+"
        }
        return "\(formatNumber(v, digits: 1)) · \(reserve)"
    }

    @State private var weightText = ""
    @State private var repsText = ""
    @FocusState private var focused: Bool

    var body: some View {
        GridRow {
            Menu {
                ForEach(SetType.allCases, id: \.self) { t in
                    Button(t.label) { update { $0.type = t } }
                }
                Button("Apagar série", systemImage: "trash", role: .destructive) {
                    store.updateActiveWorkout { w in
                        guard w.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
                        w.exercises[exerciseIndex].sets.remove(at: setIndex)
                    }
                }
            } label: {
                VStack(spacing: 0) {
                    Text(set.type.badge ?? "\(number)")
                        .font(.subheadline.bold())
                        .foregroundStyle(set.type == .warmup ? .orange : set.type == .failure ? .red : set.type == .drop ? .purple : .primary)
                }
                .frame(minWidth: 30, minHeight: 34)
            }

            Text(previousText)
                .font(.caption).foregroundStyle(.secondary)
                .fitting(1, scale: 0.6)
                .frame(maxWidth: .infinity)
                .onTapGesture {
                    guard let previous else { return }
                    update {
                        $0.weightKg = previous.weightKg
                        $0.reps = previous.reps
                        $0.durationSec = previous.durationSec
                    }
                    sync()
                }

            field($weightText, placeholder: kind == .duration ? "0" : formatNumber(target?.weightKg ?? previous?.weightKg ?? 0, digits: 1)) { text in
                let v = Double(text.replacingOccurrences(of: ",", with: "."))
                update { if kind == .duration { $0.durationSec = v.map { Int($0) } } else { $0.weightKg = v } }
            }

            if kind == .duration {
                Color.clear.frame(width: 1, height: 1)
            } else {
                field($repsText, placeholder: (target?.reps ?? previous?.reps).map(String.init) ?? "0", decimal: false) { text in
                    update { $0.reps = Int(text) }
                }
            }

            // RPE ao lado das reps: toque e escolha (6 a 10; 10 = falha).
            if WorkoutPrefs.bool(WorkoutPrefs.rpe, default: true) {
                Menu {
                    // Explicação curta no próprio menu, para quem não conhece RPE.
                    Section {
                        ForEach([10.0, 9.5, 9, 8.5, 8, 7.5, 7, 6.5, 6], id: \.self) { v in
                            Button(rpeLabel(v)) { update { $0.rpe = v } }
                        }
                        Button("Sem RPE") { update { $0.rpe = nil } }
                    } header: {
                        Text("RPE = quão pesada foi a série, pelas reps que ainda sobravam. Seu guia: 8–9 nos compostos, 9–10 na última série dos isolados.")
                    }
                } label: {
                    Text(set.rpe.map { formatNumber($0, digits: 1) } ?? "–")
                        .font(.subheadline.weight(set.rpe == nil ? .regular : .semibold)).monospacedDigit()
                        .foregroundStyle(set.rpe == nil ? Color.secondary : Color.primary)
                        .frame(width: 40, height: 34)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.12)))
                }
            }

            Button {
                let nowDone = !set.done
                update { s in
                    s.done = nowDone
                    // ✓ sem número digitado usa a meta (ou o anterior), como no Hevy.
                    if nowDone, s.reps == nil, kind != .duration { s.reps = target?.reps ?? previous?.reps }
                    if nowDone, s.weightKg == nil, kind == .weight_reps { s.weightKg = target?.weightKg ?? previous?.weightKg }
                }
                if nowDone {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onDone()
                }
                sync()
            } label: {
                Image(systemName: "checkmark")
                    .font(.subheadline.bold())
                    .foregroundStyle(set.done ? .white : .secondary)
                    .frame(width: 36, height: 34)
                    .background(RoundedRectangle(cornerRadius: 8).fill(set.done ? Color.green : Color.secondary.opacity(0.15)))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
        .background(set.done ? Color.green.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
        .onAppear(perform: sync)
        // Mudou por fora (✓, anterior, série apagada): atualiza o texto se não estiver digitando.
        .onChange(of: set) { _, _ in if !focused { sync() } }
    }

    private var previousText: String {
        guard let p = previous else { return "–" }
        if kind == .duration { return "\(p.durationSec ?? 0) s" }
        if kind == .bodyweight_reps { return "\(p.reps ?? 0) reps" }
        return "\(formatNumber(p.weightKg ?? 0, digits: 2)) × \(p.reps ?? 0)"
    }

    private func sync() {
        if kind == .duration {
            weightText = set.durationSec.map(String.init) ?? ""
        } else {
            weightText = set.weightKg.map { formatNumber($0, digits: 2).replacingOccurrences(of: ".", with: "") } ?? ""
        }
        repsText = set.reps.map(String.init) ?? ""
    }

    private func update(_ change: @escaping (inout WorkoutSet) -> Void) {
        store.updateActiveWorkout { w in
            guard w.exercises.indices.contains(exerciseIndex),
                  w.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
            change(&w.exercises[exerciseIndex].sets[setIndex])
        }
    }

    private func field(_ text: Binding<String>, placeholder: String, decimal: Bool = true, onCommit: @escaping (String) -> Void) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            .focused($focused)
            .multilineTextAlignment(.center)
            .font(.subheadline.monospacedDigit())
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.12)))
            .onChange(of: text.wrappedValue) { _, new in onCommit(new) }
    }
}

// MARK: - Descanso

struct RestTimerBar: View {
    var end: Date
    var total: Int
    var onChange: (Date?) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, Int(end.timeIntervalSince(ctx.date).rounded(.up)))
            HStack(spacing: Layout.gap) {
                Button("−15") { onChange(end.addingTimeInterval(-15)) }.buttonStyle(.glass)
                VStack(spacing: 4) {
                    Text(String(format: "%d:%02d", left / 60, left % 60)).font(.title2.bold()).monospacedDigit()
                    ProgressView(value: Double(left), total: Double(max(total, 1))).tint(.accentColor)
                }
                .frame(maxWidth: .infinity)
                Button("+15") { onChange(end.addingTimeInterval(15)) }.buttonStyle(.glass)
                Button("Pular") {
                    cancelRestNotification()
                    onChange(nil)
                }
                .buttonStyle(.glassProminent)
            }
            .padding(12)
            .glassEffect(.regular, in: .rect(cornerRadius: Layout.corner))
            .onChange(of: left) { _, l in
                if l == 0 {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onChange(nil)
                }
            }
        }
    }
}

/// Aviso de fim do descanso mesmo com o app em segundo plano.
func scheduleRestNotification(_ seconds: Int) {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        guard granted else { return }
        let content = UNMutableNotificationContent()
        content.title = "Descanso terminou"
        content.body = "Hora da próxima série."
        content.sound = WorkoutPrefs.bool(WorkoutPrefs.restSound, default: true) ? .default : nil
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        center.removePendingNotificationRequests(withIdentifiers: ["rest"])
        center.add(UNNotificationRequest(identifier: "rest", content: content, trigger: trigger))
    }
}

func cancelRestNotification() {
    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
}

// MARK: - Anilhas

struct PlateCalculatorView: View {
    @State var targetKg: Double
    @State private var barKg = 20.0

    var body: some View {
        let result = TrainingMath.platesPerSide(targetKg, barKg: barKg)
        NavigationStack {
            Form {
                Stepper("Carga total: \(formatNumber(targetKg, digits: 2)) kg", value: $targetKg, in: 0...400, step: 2.5)
                Picker("Barra", selection: $barKg) {
                    Text("20 kg").tag(20.0)
                    Text("15 kg").tag(15.0)
                    Text("10 kg").tag(10.0)
                }
                .pickerStyle(.segmented)
                Section("Anilhas em cada lado") {
                    if result.plates.isEmpty {
                        Text("Só a barra.")
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                            ForEach(Array(result.plates.enumerated()), id: \.offset) { _, p in
                                Text(formatNumber(p, digits: 2))
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .glassEffect(.regular.tint(.accentColor.opacity(0.2)), in: .capsule)
                            }
                        }
                    }
                    if result.remainderKg > 0 {
                        Text("Faltam \(formatNumber(result.remainderKg, digits: 2)) kg que não fecham com as anilhas comuns.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Anilhas")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Resumo

struct WorkoutSummaryView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    var workout: Workout
    var onClose: () -> Void

    var body: some View {
        let records = TrainingMath.newRecords(workout, history: store.state.workouts)
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                Text("Treino concluído!").font(.largeTitle.bold())
                Text(workout.name).font(.title3).foregroundStyle(.secondary)
                AdaptiveGrid(minColumnWidth: 140) {
                    StatTile(title: "Duração", value: "\(workout.durationMin()) min", symbol: "clock")
                    StatTile(title: "Volume", value: "\(formatNumber(workout.volume)) kg", symbol: "scalemass")
                    StatTile(title: "Séries", value: "\(workout.completedSets)", symbol: "list.number")
                    StatTile(title: "Recordes", value: "\(records.count)", symbol: "trophy", color: .yellow)
                }
                if !records.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(title: "Novos recordes")
                        ForEach(records, id: \.self) { r in
                            Label {
                                Text("\(store.exercisesById[r.exerciseId]?.name ?? "") · \(r.kind.rawValue): \(formatNumber(r.value, digits: 1)) (antes \(formatNumber(r.previous, digits: 1)))")
                                    .font(.subheadline)
                            } icon: { Image(systemName: "trophy.fill").foregroundStyle(.yellow) }
                        }
                    }
                    .glassCard()
                }
                if store.state.workoutsToHealth, store.state.healthSync {
                    if health.isSendingWorkouts {
                        Label("Enviando ao Apple Saúde…", systemImage: "heart").font(.footnote).foregroundStyle(.secondary)
                    } else if let err = health.workoutsError {
                        Label(err, systemImage: "heart.slash").font(.footnote).foregroundStyle(.red)
                    } else {
                        Label("Salvo no Apple Saúde (app Fitness)", systemImage: "heart.fill").font(.footnote).foregroundStyle(.pink)
                    }
                }
                Button("Fechar", action: onClose)
                    .buttonStyle(.glassProminent)
                    .frame(maxWidth: .infinity)
            }
            .padding(Layout.margin)
        }
    }
}

/// Meta do exercício nesta sessão: carga, reps de cada série, faixa e RPE, com o porquê.
struct PlanCard: View {
    var plan: ProgressionPlan
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: icon).foregroundStyle(color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Meta: \(plan.summary)").font(.subheadline.bold()).foregroundStyle(.primary)
                        Text("Faixa \(plan.range.0)–\(plan.range.1) · \(plan.rpe)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if !plan.notes.isEmpty {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).font(.caption)
                    }
                    Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 0 : -90))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if expanded {
                Text(plan.reason).font(.caption).fixedSize(horizontal: false, vertical: true)
                ForEach(plan.notes, id: \.self) { n in
                    Label(n, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .background(color.opacity(0.12), in: .rect(cornerRadius: 12))
    }

    private var icon: String {
        switch plan.action {
        case .increase: "arrow.up.circle.fill"
        case .decrease: "arrow.down.circle.fill"
        case .keep: "target"
        case .first: "sparkles"
        }
    }

    private var color: Color {
        switch plan.action {
        case .increase: .green
        case .decrease: .orange
        case .keep: .accentColor
        case .first: .purple
        }
    }
}
