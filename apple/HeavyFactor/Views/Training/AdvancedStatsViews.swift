import Charts
import HeavyFactorCore
import SwiftUI

/// Lista "Estatísticas avançadas" da aba Atleta (como no Hevy).
struct AdvancedStatsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: "Estatísticas avançadas")
            row("Séries por músculo", "Quantas séries cada músculo recebeu por semana.", "chart.line.uptrend.xyaxis") { MuscleSetsChartView() }
            Divider()
            row("Distribuição muscular (gráfico)", "Compare o período atual com o anterior.", "hexagon") { MuscleRadarView() }
            Divider()
            row("Mapa da semana", "Músculos trabalhados semana a semana.", "figure.arms.open") { WeeklyMuscleMapView() }
            Divider()
            row("Exercícios principais", "Os exercícios que você mais faz.", "dumbbell") { MainExercisesView() }
            Divider()
            row("Recordes pessoais", "Melhor carga e 1RM estimado de cada exercício.", "trophy") { PersonalRecordsListView() }
            Divider()
            row("Relatório mensal", "Resumo do mês: treinos, duração, volume e séries.", "calendar") { MonthlyReportView() }
        }
        .glassCard()
    }

    private func row<D: View>(_ title: String, _ subtitle: String, _ icon: String, @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).frame(width: 30).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Peças comuns

enum StatsPeriod: Int, CaseIterable, Identifiable {
    case d30 = 30, d90 = 90, d180 = 180, d365 = 365
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .d30: "Últimos 30 dias"
        case .d90: "Últimos 3 meses"
        case .d180: "Últimos 6 meses"
        case .d365: "Último ano"
        }
    }
    var range: (from: String, to: String) {
        let today = DayKey.today
        return (DayKey.adding(-(rawValue - 1), to: today), today)
    }
    var previous: (from: String, to: String) {
        let r = range
        return (DayKey.adding(-rawValue, to: r.from), DayKey.adding(-1, to: r.from))
    }
    var weeks: Int { max(4, rawValue / 7) }
}

struct PeriodMenu: View {
    @Binding var period: StatsPeriod
    var body: some View {
        Menu {
            Picker("Período", selection: $period) {
                ForEach(StatsPeriod.allCases) { Text($0.label).tag($0) }
            }
        } label: {
            HStack {
                Text(period.label).font(.headline)
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.glass)
    }
}

func formatDuration(_ minutes: Int) -> String {
    minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)min" : "\(minutes)min"
}

func formatVolume(_ kg: Double) -> String {
    kg >= 10_000 ? "\(formatNumber(kg / 1000))k kg" : "\(formatNumber(kg)) kg"
}

/// Quatro cartões (treinos, duração, volume, séries) com a diferença para o período anterior.
struct SummaryCards: View {
    var current: TrainingStats.Summary
    var previous: TrainingStats.Summary

    var body: some View {
        AdaptiveGrid(minColumnWidth: 150) {
            card("Treinos", "\(current.workouts)", diff: Double(current.workouts - previous.workouts)) { "\(Int(abs($0)))" }
            card("Duração", formatDuration(current.durationMin), diff: Double(current.durationMin - previous.durationMin)) { formatDuration(Int(abs($0))) }
            card("Volume", formatVolume(current.volume), diff: current.volume - previous.volume) { formatVolume(abs($0)) }
            card("Séries", "\(current.sets)", diff: Double(current.sets - previous.sets)) { "\(Int(abs($0)))" }
        }
    }

    private func card(_ title: String, _ value: String, diff: Double, _ fmt: (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).monospacedDigit().fitting(1, scale: 0.6)
            if diff != 0 {
                Label(fmt(diff), systemImage: diff > 0 ? "arrow.up" : "arrow.down")
                    .font(.subheadline).monospacedDigit()
                    .foregroundStyle(diff > 0 ? .green : .red)
            } else {
                Text("igual ao anterior").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 14)
    }
}

// MARK: - Séries por músculo

struct MuscleSetsChartView: View {
    @Environment(AppStore.self) private var store
    @State private var period: StatsPeriod = .d30
    @AppStorage("hiddenMusclesInChart") private var hiddenRaw = ""

    private var hidden: Set<String> { Set(hiddenRaw.split(separator: ",").map(String.init)) }
    private var muscles: [Muscle] { Muscle.allCases.filter { $0 != .cardio } }

    var body: some View {
        let weeks = TrainingStats.weeklyMuscleSets(store.state.workouts, exercises: store.exercisesById,
                                                    weeks: period.weeks, today: DayKey.today)
        let r = period.range
        let totals = TrainingMath.setsPerMuscle(store.state.workouts, exercises: store.exercisesById, from: r.from, to: r.to)
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                PeriodMenu(period: $period)
                Chart {
                    ForEach(muscles.filter { !hidden.contains($0.rawValue) }, id: \.self) { m in
                        ForEach(weeks) { w in
                            LineMark(x: .value("Semana", DayKey.date(w.weekStart)), y: .value("Séries", w.sets[m] ?? 0))
                                .foregroundStyle(by: .value("Músculo", m.label))
                                .symbol(.circle)
                        }
                    }
                }
                .chartLegend(.hidden)
                .chartForegroundStyleScale(domain: muscles.map(\.label), range: muscles.map(color))
                .frame(height: 260)
                .glassCard()
                VStack(spacing: 0) {
                    HStack {
                        Text("Músculo").foregroundStyle(.secondary)
                        Spacer()
                        Text("Séries no período").foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .padding(.bottom, 8)
                    ForEach(muscles.sorted { (totals[$0] ?? 0) > (totals[$1] ?? 0) }, id: \.self) { m in
                        Button {
                            toggle(m)
                        } label: {
                            HStack {
                                Image(systemName: hidden.contains(m.rawValue) ? "square" : "checkmark.square.fill")
                                    .foregroundStyle(color(m))
                                Text(m.label).foregroundStyle(.primary)
                                Spacer()
                                Text(formatNumber(totals[m] ?? 0, digits: 1)).monospacedDigit().foregroundStyle(.primary)
                            }
                            .padding(.vertical, 8)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .glassCard()
                Text("Secundários contam meia série. Toque num músculo para mostrar ou esconder a linha.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle("Séries por músculo")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ m: Muscle) {
        var h = hidden
        if h.contains(m.rawValue) { h.remove(m.rawValue) } else { h.insert(m.rawValue) }
        hiddenRaw = h.sorted().joined(separator: ",")
    }

    func color(_ m: Muscle) -> Color {
        switch m {
        case .peito: .orange
        case .costas: .red
        case .trapezio: .brown
        case .lombar: .indigo
        case .ombros: .yellow
        case .biceps: .blue
        case .triceps: .purple
        case .antebraco: .teal
        case .quadriceps: .green
        case .posteriores: .pink
        case .gluteos: .mint
        case .panturrilha: .cyan
        case .abdomen: Color(red: 0.75, green: 0.7, blue: 0.3)
        case .cardio: .gray
        }
    }
}

// MARK: - Radar

struct MuscleRadarView: View {
    @Environment(AppStore.self) private var store
    @State private var period: StatsPeriod = .d30

    var body: some View {
        let r = period.range, p = period.previous
        let cur = TrainingStats.setsPerGroup(store.state.workouts, exercises: store.exercisesById, from: r.from, to: r.to)
        let prev = TrainingStats.setsPerGroup(store.state.workouts, exercises: store.exercisesById, from: p.from, to: p.to)
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                PeriodMenu(period: $period)
                VStack(spacing: 12) {
                    RadarChart(current: cur, previous: prev)
                        .frame(maxWidth: 360)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                    HStack(spacing: 16) {
                        Label("Atual", systemImage: "circle.fill").foregroundStyle(.tint)
                        Label("Anterior", systemImage: "circle.fill").foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
                .glassCard()
                SummaryCards(current: TrainingStats.summary(store.state.workouts, from: r.from, to: r.to),
                             previous: TrainingStats.summary(store.state.workouts, from: p.from, to: p.to))
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle("Distribuição muscular")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Radar de 6 eixos (Costas, Peito, Core, Ombros, Braços, Pernas).
struct RadarChart: View {
    var current: [TrainingStats.Group: Double]
    var previous: [TrainingStats.Group: Double]

    var body: some View {
        GeometryReader { geo in
            let groups = TrainingStats.Group.allCases
            let maxV = max(1, (Array(current.values) + Array(previous.values)).max() ?? 1)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = min(geo.size.width, geo.size.height) / 2 - 34
            let point = { (i: Int, f: Double) -> CGPoint in
                let a = -Double.pi / 2 + Double(i) * 2 * .pi / Double(groups.count) - .pi / 6
                return CGPoint(x: center.x + cos(a) * radius * f, y: center.y + sin(a) * radius * f)
            }
            ZStack {
                ForEach(1...4, id: \.self) { ring in
                    polygon(groups.indices.map { point($0, Double(ring) / 4) }).stroke(.secondary.opacity(0.3), lineWidth: 1)
                }
                ForEach(groups.indices, id: \.self) { i in
                    Path { p in p.move(to: center); p.addLine(to: point(i, 1)) }.stroke(.secondary.opacity(0.3), lineWidth: 1)
                }
                let prevPts = groups.indices.map { point($0, (previous[groups[$0]] ?? 0) / maxV) }
                polygon(prevPts).fill(.secondary.opacity(0.25))
                polygon(prevPts).stroke(.secondary, lineWidth: 2)
                let curPts = groups.indices.map { point($0, (current[groups[$0]] ?? 0) / maxV) }
                polygon(curPts).fill(Color.accentColor.opacity(0.3))
                polygon(curPts).stroke(Color.accentColor, lineWidth: 2.5)
                ForEach(groups.indices, id: \.self) { i in
                    let pt = point(i, 1.18)
                    VStack(spacing: 0) {
                        Text(groups[i].label).font(.caption)
                        Text(formatNumber(current[groups[i]] ?? 0)).font(.caption2.bold()).monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                    .position(pt)
                }
            }
        }
    }

    private func polygon(_ pts: [CGPoint]) -> Path {
        Path { p in
            guard let f = pts.first else { return }
            p.move(to: f)
            for q in pts.dropFirst() { p.addLine(to: q) }
            p.closeSubpath()
        }
    }
}

// MARK: - Mapa da semana

struct WeeklyMuscleMapView: View {
    @Environment(AppStore.self) private var store
    @State private var weekStart = TrainingMath.weekStart(DayKey.today)

    var body: some View {
        let end = DayKey.adding(6, to: weekStart)
        let sets = TrainingMath.setsPerMuscle(store.state.workouts, exercises: store.exercisesById, from: weekStart, to: end)
        let trainedDays = Set(store.finishedWorkouts.map(\.day))
        let muscles = TrainingMath.volumeMuscles
        let range = TrainingMath.weeklySetsRange
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                HStack {
                    Button { weekStart = DayKey.adding(-7, to: weekStart) } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(title(weekStart, end)).font(.headline)
                    Spacer()
                    Button { weekStart = DayKey.adding(7, to: weekStart) } label: { Image(systemName: "chevron.right") }
                        .disabled(weekStart >= TrainingMath.weekStart(DayKey.today))
                }
                Grid(horizontalSpacing: 6) {
                    GridRow {
                        ForEach(0..<7, id: \.self) { i in
                            let day = DayKey.adding(i, to: weekStart)
                            VStack(spacing: 4) {
                                Text(DayKey.date(day).formatted(.dateTime.weekday(.narrow))).font(.caption).foregroundStyle(.secondary)
                                Text(DayKey.date(day).formatted(.dateTime.day())).font(.subheadline.bold())
                                Circle().fill(trainedDays.contains(day) ? Color.accentColor : .clear).frame(width: 6, height: 6)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(.secondary.opacity(0.12), in: .rect(cornerRadius: 10))
                        }
                    }
                }
                AdaptiveGrid(minColumnWidth: 100) {
                    ForEach(muscles, id: \.self) { m in
                        let n = sets[m] ?? 0
                        let indirect = TrainingMath.indirectMuscles.contains(m)
                        VStack(spacing: 4) {
                            Text(m.label).font(.caption.weight(.semibold)).fitting(1, scale: 0.7)
                            Text(formatNumber(n, digits: 1)).font(.title3.bold()).monospacedDigit()
                            Text(indirect ? "séries · indireto" : "séries").font(.caption2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 74)
                        .foregroundStyle(!indirect && n >= Double(range.lowerBound) * 0.5 ? .white : .primary)
                        .background(indirect ? Color.secondary.opacity(0.12) : heat(n, goal: Double(range.lowerBound)),
                                    in: .rect(cornerRadius: 14))
                    }
                }
                HStack(spacing: 8) {
                    Text("Menos").font(.caption2).foregroundStyle(.secondary)
                    ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { f in
                        RoundedRectangle(cornerRadius: 4).fill(heat(f * 10, goal: 10)).frame(width: 22, height: 12)
                    }
                    Text("Mais").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Text("meta \(range.lowerBound)–\(range.upperBound)/semana").font(.caption2).foregroundStyle(.secondary)
                }
                Text("Trapézio, lombar e antebraço não têm meta própria (indireto): já trabalham nas remadas, no terra e nas pegadas.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle("Mapa da semana")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func heat(_ n: Double, goal: Double) -> Color {
        guard n > 0 else { return Color.secondary.opacity(0.12) }
        let f = min(1, n / max(1, goal))
        return Color.accentColor.opacity(0.25 + 0.75 * f)
    }

    private func title(_ from: String, _ to: String) -> String {
        let a = DayKey.date(from), b = DayKey.date(to)
        return "\(a.formatted(.dateTime.day())) – \(b.formatted(.dateTime.day().month(.abbreviated).year()))"
    }
}

// MARK: - Exercícios principais

struct MainExercisesView: View {
    @Environment(AppStore.self) private var store
    @State private var period: StatsPeriod = .d30

    var body: some View {
        let r = period.range
        let list = TrainingStats.exerciseCounts(store.state.workouts, from: r.from, to: r.to)
        List {
            Section { PeriodMenu(period: $period).listRowBackground(Color.clear).listRowInsets(.init()) }
            Section {
                if list.isEmpty { Text("Nenhum treino neste período.").foregroundStyle(.secondary) }
                ForEach(list, id: \.exerciseId) { item in
                    if let ex = store.exercisesById[item.exerciseId] {
                        NavigationLink { ExerciseDetailView(exercise: ex) } label: {
                            HStack(spacing: 12) {
                                ExerciseThumb(exercise: ex, size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ex.name).font(.subheadline.weight(.semibold))
                                    Text(item.count == 1 ? "1 vez" : "\(item.count) vezes").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Exercícios principais")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Recordes pessoais

struct PersonalRecordsListView: View {
    @Environment(AppStore.self) private var store
    @State private var query = ""

    var body: some View {
        let ids = Set(store.finishedWorkouts.flatMap { $0.exercises.map(\.exerciseId) })
        let items: [(Exercise, PersonalRecords)] = ids.compactMap { id in
            guard let ex = store.exercisesById[id], ex.kind == .weight_reps else { return nil }
            let r = TrainingMath.personalRecords(store.finishedWorkouts, exerciseId: id)
            return r.heaviestKg > 0 ? (ex, r) : nil
        }
        .filter { query.isEmpty || $0.0.name.localizedStandardContains(query) }
        .sorted { $0.0.name < $1.0.name }
        List(items, id: \.0.id) { ex, r in
            NavigationLink { ExerciseDetailView(exercise: ex) } label: {
                HStack(spacing: 12) {
                    ExerciseThumb(exercise: ex, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name).font(.subheadline.weight(.semibold))
                        Text("Maior carga \(formatNumber(r.heaviestKg, digits: 1)) kg · 1RM est. \(formatNumber(r.best1RM, digits: 1)) kg")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay { if items.isEmpty { ContentUnavailableView("Sem recordes ainda", systemImage: "trophy") } }
        .searchable(text: $query, prompt: "Buscar exercício")
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Recordes pessoais")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Relatório mensal

struct MonthlyReportView: View {
    enum Metric: String, CaseIterable, Identifiable {
        case workouts = "Treinos", duration = "Duração", volume = "Volume", sets = "Séries"
        var id: String { rawValue }
        func value(_ s: TrainingStats.Summary) -> Double {
            switch self {
            case .workouts: Double(s.workouts)
            case .duration: Double(s.durationMin) / 60
            case .volume: s.volume / 1000
            case .sets: Double(s.sets)
            }
        }
        func text(_ s: TrainingStats.Summary) -> String {
            switch self {
            case .workouts: "\(s.workouts)"
            case .duration: formatDuration(s.durationMin)
            case .volume: formatVolume(s.volume)
            case .sets: "\(s.sets)"
            }
        }
        var unit: String {
            switch self {
            case .workouts: "treinos"
            case .duration: "horas"
            case .volume: "mil kg"
            case .sets: "séries"
            }
        }
    }

    @Environment(AppStore.self) private var store
    @State private var month = String(DayKey.today.prefix(7))
    @State private var metric: Metric = .workouts

    var body: some View {
        let months = TrainingStats.monthly(store.state.workouts, months: 12, endingAt: month)
        let cur = months.last!.summary
        let prev = months.count > 1 ? months[months.count - 2].summary : .init()
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                HStack {
                    Button { month = TrainingStats.addMonths(-1, to: month) } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(monthTitle(month)).font(.title2.bold())
                    Spacer()
                    Button { month = TrainingStats.addMonths(1, to: month) } label: { Image(systemName: "chevron.right") }
                        .disabled(month >= String(DayKey.today.prefix(7)))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(metric.text(cur)).font(.title.bold()).monospacedDigit()
                    Chart(months) { m in
                        BarMark(x: .value("Mês", monthShort(m.month)), y: .value(metric.unit, metric.value(m.summary)))
                            .foregroundStyle(m.month == month ? Color.accentColor : Color.secondary.opacity(0.45))
                            .cornerRadius(4)
                    }
                    .frame(height: 220)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Metric.allCases) { m in
                                Button(m.rawValue) { metric = m }
                                    .buttonStyle(.plain)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Capsule().fill(m == metric ? Color.accentColor : Color.secondary.opacity(0.18)))
                                    .foregroundStyle(m == metric ? Color.white : Color.primary)
                            }
                        }
                    }
                }
                .glassCard()
                SectionTitle(title: "Resumo")
                SummaryCards(current: cur, previous: prev)
                ShareLink(item: shareText(cur)) {
                    Label("Compartilhar", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle("Relatório mensal")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func date(_ m: String) -> Date { DayKey.date(m + "-01") }
    private func monthTitle(_ m: String) -> String { date(m).formatted(.dateTime.month(.wide).year()).capitalized }
    private func monthShort(_ m: String) -> String { String(date(m).formatted(.dateTime.month(.narrow))) + "·" + m.suffix(2) }

    private func shareText(_ s: TrainingStats.Summary) -> String {
        "\(monthTitle(month)) no HeavyFactor: \(s.workouts) treinos, \(formatDuration(s.durationMin)), \(formatVolume(s.volume)) de volume e \(s.sets) séries."
    }
}
