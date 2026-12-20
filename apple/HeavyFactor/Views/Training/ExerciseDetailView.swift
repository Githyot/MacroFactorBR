import Charts
import HeavyFactorCore
import SwiftUI
import Translation

/// Tela do exercício: Resumo (gráfico, recordes, recordes por reps), Histórico e Como fazer.
struct ExerciseDetailView: View {
    @Environment(AppStore.self) private var store
    var exercise: Exercise

    enum Section: String, CaseIterable { case resumo = "Resumo", historico = "Histórico", comoFazer = "Como fazer" }
    @State private var section: Section = .resumo

    var body: some View {
        let sessions = ExerciseStats.sessions(store.finishedWorkouts, exerciseId: exercise.id)
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.gap) {
                Picker("Seção", selection: $section) {
                    ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                switch section {
                case .resumo: ExerciseSummary(exercise: exercise, sessions: sessions)
                case .historico: ExerciseHistory(sessions: sessions)
                case .comoFazer: ExerciseHowTo(exercise: exercise)
                }
            }
            .padding(Layout.margin)
        }
        .screenBackground()
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Resumo

private struct ExerciseSummary: View {
    var exercise: Exercise
    var sessions: [ExerciseStats.Session]
    @State private var metric: ExerciseStats.Metric = .heaviest
    @State private var period: Period = .year
    @State private var selectedDate: Date?

    enum Period: String, CaseIterable {
        case months3 = "3 meses", months6 = "6 meses", year = "1 ano", all = "Tudo"
        var start: Date? {
            let cal = Calendar.current
            switch self {
            case .months3: return cal.date(byAdding: .month, value: -3, to: .now)
            case .months6: return cal.date(byAdding: .month, value: -6, to: .now)
            case .year: return cal.date(byAdding: .year, value: -1, to: .now)
            case .all: return nil
            }
        }
    }

    var body: some View {
        let records = ExerciseStats.records(sessions)
        VStack(alignment: .leading, spacing: Layout.gap) {
            header
            if sessions.isEmpty {
                Text("Faça este exercício num treino para ver gráfico e recordes aqui.")
                    .font(.subheadline).foregroundStyle(.secondary).glassCard()
            } else {
                chartCard
                recordsCard(records)
                repRecordsCard
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Spacer()
                ExerciseThumb(exercise: exercise, size: 200, animated: true)
                Spacer()
            }
            Text(exercise.name).font(.title3.bold()).fitting(2, scale: 0.8)
            Text("Principal: \(exercise.primary.label)").font(.subheadline).foregroundStyle(.secondary)
            if !exercise.secondary.isEmpty {
                Text("Secundários: \(exercise.secondary.map(\.label).joined(separator: ", "))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Text("Equipamento: \(exercise.equipment.label)").font(.subheadline).foregroundStyle(.secondary)
        }
        .glassCard()
    }

    private var chartCard: some View {
        let points = sessions.filter { s in period.start.map { s.date >= $0 } ?? true }.reversed()
            .map { (date: $0.date, value: metric.value($0)) }
            .filter { $0.value > 0 }
        let shown = selectedDate.flatMap { d in points.min { abs($0.date.timeIntervalSince(d)) < abs($1.date.timeIntervalSince(d)) } } ?? points.last
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if let shown {
                    Text("\(formatNumber(shown.value, digits: metric == .oneRM ? 1 : 0)) \(metric.unit)")
                        .font(.title2.bold()).monospacedDigit()
                    Text(shown.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "pt_BR"))))
                        .font(.subheadline).foregroundStyle(.tint)
                }
                Spacer(minLength: 8)
                Menu {
                    Picker("Período", selection: $period) {
                        ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    HStack(spacing: 4) { Text(period.rawValue); Image(systemName: "chevron.down").font(.caption) }
                        .font(.subheadline.weight(.medium))
                }
            }
            if points.count >= 2 {
                Chart(points, id: \.date) { p in
                    LineMark(x: .value("Dia", p.date), y: .value(metric.label, p.value))
                    PointMark(x: .value("Dia", p.date), y: .value(metric.label, p.value)).symbolSize(20)
                    if let shown, shown.date == p.date {
                        RuleMark(x: .value("Dia", p.date)).foregroundStyle(.secondary.opacity(0.5))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXSelection(value: $selectedDate)
                .frame(height: 180)
            } else {
                Text("Poucos treinos neste período para desenhar o gráfico.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ExerciseStats.Metric.allCases) { m in
                        Button(m.label) {
                            metric = m
                            selectedDate = nil
                        }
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
    }

    private func recordsCard(_ r: ExerciseStats.Records) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("Recordes", systemImage: "trophy.fill").font(.headline).foregroundStyle(.yellow).padding(.bottom, 8)
            recordRow("Maior carga", "\(formatNumber(r.heaviestKg, digits: 1)) kg")
            Divider()
            recordRow("Melhor 1RM estimado", "\(formatNumber(r.best1RM, digits: 1)) kg")
            Divider()
            recordRow("Melhor série", r.bestSet.map { "\(formatNumber($0.weightKg ?? 0, digits: 1)) kg × \($0.reps ?? 0)" } ?? "–")
            Divider()
            recordRow("Melhor volume numa sessão", "\(formatNumber(r.bestSessionVolume)) kg")
            Divider()
            recordRow("Mais reps numa série", "\(r.mostReps)")
        }
        .glassCard()
    }

    private func recordRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).fitting(1, scale: 0.8)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(.tint).monospacedDigit()
        }
        .padding(.vertical, 10)
    }

    private var repRecordsCard: some View {
        let rows = ExerciseStats.repRecords(sessions)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Recordes por repetições").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: Layout.gap, verticalSpacing: 8) {
                GridRow {
                    Text("Reps").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("Maior carga").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(rows, id: \.reps) { row in
                    GridRow {
                        Text("\(row.reps)").monospacedDigit().frame(width: 44, alignment: .leading)
                        Text("\(formatNumber(row.kg, digits: 1)) kg").monospacedDigit()
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                }
            }
        }
        .glassCard()
    }
}

// MARK: - Histórico

private struct ExerciseHistory: View {
    @Environment(AppStore.self) private var store
    var sessions: [ExerciseStats.Session]

    var body: some View {
        if sessions.isEmpty {
            Text("Nenhum treino com este exercício ainda.").font(.subheadline).foregroundStyle(.secondary).glassCard()
        }
        LazyVStack(spacing: Layout.gap) {
            ForEach(sessions) { s in
                VStack(alignment: .leading, spacing: 8) {
                    if let w = store.finishedWorkouts.first(where: { $0.id == s.workoutId }) {
                        NavigationLink { WorkoutDetailView(workout: w) } label: { title(s) }.buttonStyle(.plain)
                    } else {
                        title(s)
                    }
                    Grid(alignment: .leading, horizontalSpacing: Layout.gap, verticalSpacing: 6) {
                        GridRow {
                            Text("Série").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text("Carga e reps").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        let numbers = setNumbers(s.sets)
                        ForEach(Array(s.sets.enumerated()), id: \.offset) { i, set in
                            GridRow {
                                Text(numbers[i])
                                    .fontWeight(.semibold)
                                    .foregroundStyle(set.type == .warmup ? Color.orange : set.type == .normal ? Color.primary : Color.red)
                                    .frame(width: 44, alignment: .leading)
                                Text(set.durationSec.map { "\($0) s" } ?? "\(formatNumber(set.weightKg ?? 0, digits: 1)) kg × \(set.reps ?? 0)")
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .glassCard(padding: 14)
            }
        }
    }

    private func title(_ s: ExerciseStats.Session) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.workoutName).font(.headline)
                Text(s.date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(Locale(identifier: "pt_BR"))))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }
        .contentShape(.rect)
    }

    /// Aquecimento = A, falha = F, drop = D; as normais são numeradas 1, 2, 3…
    private func setNumbers(_ sets: [WorkoutSet]) -> [String] {
        var n = 0
        return sets.map { s in
            if let b = s.type.badge { return b }
            n += 1
            return "\(n)"
        }
    }
}

// MARK: - Como fazer

private struct ExerciseHowTo: View {
    var exercise: Exercise
    @State private var translated: [String]?
    @State private var failed = false
    @State private var config = TranslationSession.Configuration(source: Locale.Language(identifier: "en"),
                                                                 target: Locale.Language(identifier: "pt-BR"))
    @AppStorage("guideLanguage") private var langRaw = GuideLanguage.device.rawValue
    @State private var showRules = false
    /// Posição dos pés escolhida nos botões abaixo da animação (nil = padrão).
    @State private var variantKey: String?

    private var lang: GuideLanguage { GuideLanguage(rawValue: langRaw) ?? .pt }
    private var langKey: String { lang == .pt ? "pt" : "en" }
    private var guide: ExerciseGuide? { TrainingLibrary.guide(exercise.id, lang) }
    private var steps: [String] { TrainingLibrary.instructions[exercise.id] ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.gap) {
            let motion = MotionLibrary.motion(exercise.id)
            let variant = motion?.variants?.first { $0.key == variantKey } ?? motion?.variants?.first
            if let motion {
                MotionPlayer(motion: motion.with(variant: variant?.key), exercise: exercise, variant: variant)
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity)
                if let variants = motion.variants, variants.count > 1 {
                    footPositions(variants, selected: variant)
                }
            }
            if MotionLibrary.body != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text(lang == .pt ? "Músculos trabalhados" : "Muscles worked").font(.headline)
                    MuscleMapView(exercise: exercise, variant: variant)
                }
                .glassCard()
            }
            if let feet = MotionLibrary.motion(exercise.id)?.feet?[lang == .pt ? "pt" : "en"], !feet.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label(lang == .pt ? "Posição dos pés" : "Foot position", systemImage: "shoeprints.fill").font(.headline)
                    ForEach(Array(feet.enumerated()), id: \.offset) { _, tip in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("•").foregroundStyle(.secondary)
                            Text(tip).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()
            }
            if let guide {
                guideCard(guide)
            } else {
                fallbackSteps
            }
            Button {
                showRules = true
            } label: {
                Label(lang == .pt ? "Regras gerais do treino" : "General training rules", systemImage: "list.bullet.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .sheet(isPresented: $showRules) {
            NavigationStack { TrainingRulesView() }
        }
    }

    /// Botões de posição dos pés: trocam a animação, os músculos pintados e a dica.
    private func footPositions(_ variants: [MotionVariant], selected: MotionVariant?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(lang == .pt ? "Posição dos pés" : "Foot position", systemImage: "shoeprints.fill")
                .font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(variants) { v in
                        let on = v.key == selected?.key
                        Button(v.label[langKey] ?? v.key) { withAnimation(.smooth) { variantKey = v.key } }
                            .font(.caption)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(on ? Color.accentColor : Color.secondary.opacity(0.18)))
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            if let tip = selected?.tip?[langKey], !tip.isEmpty {
                Text(tip).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func guideCard(_ g: ExerciseGuide) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(lang == .pt ? "Como fazer" : "How to").font(.headline)
                Spacer()
                Picker("Idioma", selection: $langRaw) {
                    Text("PT").tag(GuideLanguage.pt.rawValue)
                    Text("EN").tag(GuideLanguage.en.rawValue)
                }
                .pickerStyle(.segmented)
                .frame(width: 110)
            }
            section(lang == .pt ? "Ajuste" : "Setup", "slider.horizontal.3", g.setup, numbered: false)
            section(lang == .pt ? "Execução" : "Execution", "figure.strengthtraining.traditional", g.steps, numbered: true)
            if let m = g.mistakes, !m.isEmpty {
                section(lang == .pt ? "Erros comuns" : "Common mistakes", "exclamationmark.triangle", m, numbered: false, tint: .orange)
            }
            if let tip = g.tip {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb").foregroundStyle(.yellow)
                    Text(.init(tip)).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .background(.yellow.opacity(0.12), in: .rect(cornerRadius: 12))
            }
        }
        .glassCard()
    }

    private func section(_ title: String, _ icon: String, _ items: [String], numbered: Bool, tint: Color = .accentColor) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.subheadline.bold()).foregroundStyle(tint)
            ForEach(Array(items.enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(numbered ? "\(i + 1)." : "•").font(.subheadline.bold()).foregroundStyle(.secondary)
                        .frame(width: 20, alignment: .trailing)
                    // **negrito** do texto vira negrito de verdade.
                    Text(.init(line)).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private var fallbackSteps: some View {
        if steps.isEmpty {
            Text("Ainda não há passo a passo para este exercício.").font(.subheadline).foregroundStyle(.secondary).glassCard()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Passo a passo").font(.headline)
                let shown = lang == .en ? steps : (translated ?? steps)
                ForEach(Array(shown.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(.tint).frame(width: 22)
                        Text(step).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if lang == .pt && translated == nil {
                    if failed {
                        Text("Não deu para traduzir agora. Toque abaixo para tentar de novo (o iPhone pode pedir para baixar o português).")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Traduzir para português", systemImage: "translate") { retranslate() }
                            .font(.subheadline)
                    } else {
                        Text("Traduzindo para português no iPhone…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("Fonte: Free Exercise DB (domínio público). Explicação própria ainda não escrita para este exercício.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .glassCard()
            // Tradução no próprio aparelho. prepareTranslation() pede para baixar o idioma se faltar.
            .translationTask(config) { session in
                guard lang == .pt, !steps.isEmpty, translated == nil else { return }
                do {
                    try await session.prepareTranslation()
                    let requests = steps.enumerated().map { TranslationSession.Request(sourceText: $1, clientIdentifier: "\($0)") }
                    let responses = try await session.translations(from: requests)
                    let byId = Dictionary(uniqueKeysWithValues: responses.compactMap { r in r.clientIdentifier.map { ($0, r.targetText) } })
                    translated = steps.indices.map { byId["\($0)"] ?? steps[$0] }
                    failed = false
                } catch {
                    failed = true
                }
            }
        }
    }

    private func retranslate() {
        failed = false
        config.invalidate()
    }
}

/// Regras gerais do guia de treino (dupla progressão, RPE, cadência, aquecimento…).
struct TrainingRulesView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("guideLanguage") private var langRaw = GuideLanguage.device.rawValue
    private var lang: GuideLanguage { GuideLanguage(rawValue: langRaw) ?? .pt }

    var body: some View {
        List {
            Section {
                Picker("Idioma", selection: $langRaw) {
                    Text("Português").tag(GuideLanguage.pt.rawValue)
                    Text("English").tag(GuideLanguage.en.rawValue)
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(TrainingLibrary.trainingRules(lang), id: \.self) { rule in
                    Text(.init(rule)).font(.subheadline).padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(lang == .pt ? "Regras do treino" : "Training rules")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(lang == .pt ? "Fechar" : "Close") { dismiss() } } }
    }
}
