import Charts
import HeavyFactorCore
import SwiftUI

/// Aba "Início" do modo Treino: sequência semanal, gráfico das semanas e histórico de treinos.
struct WorkoutHistoryView: View {
    @Environment(AppStore.self) private var store
    @State private var metric: Metric = .volume

    enum Metric: String, CaseIterable { case volume = "Volume", duration = "Duração", sets = "Séries" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.gap) {
                    summaryGrid
                    weeklyChart
                    SectionTitle(title: "Treinos", trailing: "\(store.finishedWorkouts.count)")
                    if store.finishedWorkouts.isEmpty {
                        Text("Os treinos concluídos aparecem aqui, com volume, duração e recordes.")
                            .font(.subheadline).foregroundStyle(.secondary).glassCard()
                    }
                    LazyVStack(spacing: Layout.gap) {
                        ForEach(store.finishedWorkouts.prefix(100)) { w in
                            NavigationLink { WorkoutDetailView(workout: w) } label: { WorkoutRow(workout: w) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .padding(Layout.margin)
            }
            .screenBackground()
            .navigationTitle("Início")
            .toolbar { ToolbarItem(placement: .topBarLeading) { ModeMenu() } }
        }
    }

    private var summaryGrid: some View {
        let today = DayKey.today
        let week = TrainingMath.weeklyTotals(store.state.workouts, weeks: 1, today: today).first
        return AdaptiveGrid(minColumnWidth: 140) {
            StatTile(title: "Sequência", value: "\(TrainingMath.weekStreak(store.state.workouts, today: today)) sem.",
                     detail: "semanas seguidas treinando", symbol: "flame", color: .orange)
            StatTile(title: "Esta semana", value: "\(week?.workouts ?? 0) treinos",
                     detail: "\(formatNumber(week?.volume ?? 0)) kg de volume", symbol: "calendar", color: MacroColor.kcal)
        }
    }

    private var weeklyChart: some View {
        let weeks = TrainingMath.weeklyTotals(store.state.workouts, weeks: 12, today: DayKey.today)
        return VStack(alignment: .leading, spacing: 10) {
            Picker("Métrica", selection: $metric) {
                ForEach(Metric.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Chart(weeks) { w in
                BarMark(
                    x: .value("Semana", DayKey.date(w.weekStart), unit: .weekOfYear),
                    y: .value(metric.rawValue, metric == .volume ? w.volume : metric == .duration ? Double(w.durationMin) : Double(w.sets))
                )
                .foregroundStyle(MacroColor.kcal.gradient)
                .cornerRadius(4)
            }
            .frame(height: 150)
            Text("Últimas 12 semanas").font(.caption).foregroundStyle(.secondary)
        }
        .glassCard()
    }
}

struct WorkoutRow: View {
    @Environment(AppStore.self) private var store
    var workout: Workout

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(workout.name).font(.headline).fitting()
                Spacer(minLength: 8)
                Text(workout.startDate.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "pt_BR"))))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Grid(alignment: .leading, horizontalSpacing: Layout.gap) {
                GridRow {
                    mini("Duração", "\(workout.durationMin()) min")
                    mini("Volume", "\(formatNumber(workout.volume)) kg")
                    mini("Séries", "\(workout.completedSets)")
                }
            }
            Text(workout.exercises.compactMap { store.exercisesById[$0.exerciseId]?.name }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .glassCard(padding: 14)
    }

    private func mini(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t).font(.caption2).foregroundStyle(.secondary)
            Text(v).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .fitting(1, scale: 0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WorkoutDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var workout: Workout
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                WorkoutRow(workout: workout)
                ForEach(workout.exercises) { e in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.exercisesById[e.exerciseId]?.name ?? e.exerciseId).font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: Layout.gap, verticalSpacing: 4) {
                            ForEach(Array(e.sets.enumerated()), id: \.offset) { i, s in
                                GridRow {
                                    Text(s.type.badge ?? "\(i + 1)").foregroundStyle(.secondary).frame(width: 24)
                                    Text(s.durationSec.map { "\($0) s" } ?? "\(formatNumber(s.weightKg ?? 0, digits: 2)) kg × \(s.reps ?? 0)")
                                        .monospacedDigit()
                                    Text("1RM ~\(formatNumber(TrainingMath.estimate1RM(weightKg: s.weightKg ?? 0, reps: s.reps ?? 0), digits: 1))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .font(.subheadline)
                    }
                    .glassCard(padding: 14)
                }
                Button("Apagar treino", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    .buttonStyle(.glass).frame(maxWidth: .infinity)
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle(workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Apagar este treino do histórico?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Apagar", role: .destructive) {
                store.deleteWorkout(workout.id)
                dismiss()
            }
        }
    }
}

/// Detalhe do exercício: animação, recordes e evolução do 1RM estimado.
struct ExerciseDetailView: View {
    @Environment(AppStore.self) private var store
    var exercise: Exercise

    var body: some View {
        let history = store.finishedWorkouts
        let pr = TrainingMath.personalRecords(history, exerciseId: exercise.id)
        let points: [(Date, Double)] = history.reversed().compactMap { w in
            guard let e = w.exercises.first(where: { $0.exerciseId == exercise.id }) else { return nil }
            let best = TrainingMath.records(e.sets).best1RM
            return best > 0 ? (w.startDate, best) : nil
        }
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                HStack {
                    Spacer()
                    ExerciseThumb(exercise: exercise, size: 220, animated: true)
                    Spacer()
                }
                .glassCard()
                Text("\(exercise.primary.label)\(exercise.secondary.isEmpty ? "" : " · " + exercise.secondary.map(\.label).joined(separator: ", ")) · \(exercise.equipment.label)")
                    .font(.subheadline).foregroundStyle(.secondary)
                AdaptiveGrid(minColumnWidth: 140) {
                    StatTile(title: "Maior carga", value: "\(formatNumber(pr.heaviestKg, digits: 1)) kg", symbol: "scalemass")
                    StatTile(title: "1RM estimado", value: "\(formatNumber(pr.best1RM, digits: 1)) kg", symbol: "trophy", color: .yellow)
                    StatTile(title: "Melhor série", value: "\(formatNumber(pr.bestSetVolume)) kg", detail: "carga × reps", symbol: "chart.bar")
                    StatTile(title: "Mais reps", value: "\(pr.mostReps)", symbol: "repeat")
                }
                if points.count >= 2 {
                    VStack(alignment: .leading) {
                        SectionTitle(title: "1RM estimado")
                        Chart(points, id: \.0) { p in
                            LineMark(x: .value("Dia", p.0), y: .value("kg", p.1)).interpolationMethod(.catmullRom)
                            PointMark(x: .value("Dia", p.0), y: .value("kg", p.1))
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 160)
                    }
                    .glassCard()
                }
                Text("Imagens: Free Exercise DB (domínio público)").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Aba "Atleta": séries por músculo na semana (meta 10–20) e exercícios mais feitos.
struct AthleteView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.gap) {
                    muscleGrid
                    topExercises
                }
                .padding(Layout.margin)
            }
            .screenBackground()
            .navigationTitle("Atleta")
            .toolbar { ToolbarItem(placement: .topBarLeading) { ModeMenu() } }
        }
    }

    private var muscleGrid: some View {
        let today = DayKey.today
        let sets = TrainingMath.setsPerMuscle(store.state.workouts, exercises: store.exercisesById,
                                              from: DayKey.adding(-6, to: today), to: today)
        let range = TrainingMath.weeklySetsRange
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Séries por músculo (7 dias)", trailing: "meta \(range.lowerBound)–\(range.upperBound)")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                ForEach(Muscle.allCases.filter { $0 != .cardio }, id: \.self) { m in
                    let n = sets[m] ?? 0
                    GridRow {
                        Text(m.label).font(.subheadline).fitting(1, scale: 0.7)
                        ProgressBar(value: n, goal: Double(range.lowerBound),
                                    color: n >= Double(range.lowerBound) ? .green : n > 0 ? .orange : .secondary, height: 8)
                        Text(formatNumber(n, digits: 1)).font(.subheadline).monospacedDigit()
                            .frame(minWidth: 34, alignment: .trailing)
                    }
                }
            }
            Text("Secundários contam meia série. Abaixo de 10 por semana o estímulo para hipertrofia é menor; acima de 20 o ganho extra é pequeno.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .glassCard()
    }

    private var topExercises: some View {
        var counts: [String: Int] = [:]
        for w in store.finishedWorkouts.prefix(60) { for e in w.exercises { counts[e.exerciseId, default: 0] += 1 } }
        let top = counts.sorted { $0.value > $1.value }.prefix(8)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Exercícios mais feitos")
            if top.isEmpty { Text("Sem treinos ainda.").foregroundStyle(.secondary).font(.subheadline) }
            ForEach(Array(top), id: \.key) { id, n in
                if let ex = store.exercisesById[id] {
                    NavigationLink { ExerciseDetailView(exercise: ex) } label: {
                        HStack(spacing: 10) {
                            ExerciseThumb(exercise: ex, size: 36)
                            Text(ex.name).fitting(1, scale: 0.8)
                            Spacer(minLength: 8)
                            Text("\(n)x").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .tint(.primary)
                }
            }
        }
        .glassCard()
    }
}
