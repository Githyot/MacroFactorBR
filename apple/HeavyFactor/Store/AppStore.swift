import Foundation
import HeavyFactorCore
import Observation

/// Tudo o que o app guarda no aparelho (arquivo JSON em Application Support).
struct PersistedState: Codable {
    var profile: Profile?
    var customFoods: [String: Food] = [:]
    var entries: [DiaryEntry] = []
    var weights: [WeightEntry] = []
    var favorites: [String] = []
    var trainingDays: Set<String> = []
    /// Ler e gravar o peso no Apple Saúde.
    var healthSync = false
    var lastHealthSync: Date?
    /// O peso do perfil acompanha a última pesagem (e com ela as metas).
    var autoWeightFromLog = true

    // Treino
    var workouts: [Workout] = []
    var routines: [String: Routine] = [:]
    var customExercises: [String: Exercise] = [:]
    /// Treino em andamento: salvo para não se perder se o app fechar.
    var activeWorkout: Workout?
    /// Grava os treinos concluídos no Apple Saúde.
    var workoutsToHealth = true

    // Suplementação
    var supplements: [String: Supplement] = [:]
    var supplementLog: SupplementLog = [:]

    var appMode: AppMode = .dieta

    // Backup automático numa pasta escolhida (ex.: iCloud Drive)
    var backupBookmark: Data?
    var backupFolderName: String?
    var autoBackup = true
    var lastBackupAt: Date?

    init() {}

    // Campos que faltarem num arquivo antigo ficam com o valor padrão (nada se perde ao atualizar o app).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile)
        customFoods = try c.decodeIfPresent([String: Food].self, forKey: .customFoods) ?? [:]
        entries = try c.decodeIfPresent([DiaryEntry].self, forKey: .entries) ?? []
        weights = try c.decodeIfPresent([WeightEntry].self, forKey: .weights) ?? []
        favorites = try c.decodeIfPresent([String].self, forKey: .favorites) ?? []
        trainingDays = try c.decodeIfPresent(Set<String>.self, forKey: .trainingDays) ?? []
        healthSync = try c.decodeIfPresent(Bool.self, forKey: .healthSync) ?? false
        lastHealthSync = try c.decodeIfPresent(Date.self, forKey: .lastHealthSync)
        autoWeightFromLog = try c.decodeIfPresent(Bool.self, forKey: .autoWeightFromLog) ?? true
        workouts = try c.decodeIfPresent([Workout].self, forKey: .workouts) ?? []
        routines = try c.decodeIfPresent([String: Routine].self, forKey: .routines) ?? [:]
        customExercises = try c.decodeIfPresent([String: Exercise].self, forKey: .customExercises) ?? [:]
        activeWorkout = try c.decodeIfPresent(Workout.self, forKey: .activeWorkout)
        workoutsToHealth = try c.decodeIfPresent(Bool.self, forKey: .workoutsToHealth) ?? true
        supplements = try c.decodeIfPresent([String: Supplement].self, forKey: .supplements) ?? [:]
        supplementLog = try c.decodeIfPresent(SupplementLog.self, forKey: .supplementLog) ?? [:]
        appMode = try c.decodeIfPresent(AppMode.self, forKey: .appMode) ?? .dieta
        backupBookmark = try c.decodeIfPresent(Data.self, forKey: .backupBookmark)
        backupFolderName = try c.decodeIfPresent(String.self, forKey: .backupFolderName)
        autoBackup = try c.decodeIfPresent(Bool.self, forKey: .autoBackup) ?? true
        lastBackupAt = try c.decodeIfPresent(Date.self, forKey: .lastBackupAt)
    }
}

enum AppMode: String, Codable { case dieta, treino }

@MainActor
@Observable
final class AppStore {
    private(set) var state: PersistedState
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        let url = fileURL ?? AppStore.defaultURL
        self.fileURL = url
        if let data = try? Data(contentsOf: url),
           let decoded = try? AppStore.decoder.decode(PersistedState.self, from: data) {
            state = decoded
        } else {
            state = PersistedState()
        }
    }

    static var defaultURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("heavyfactor-state.json")
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// Avisado a cada alteração (o backup automático usa para agendar a cópia).
    @ObservationIgnored var onChange: (() -> Void)?

    private func mutate(_ change: (inout PersistedState) -> Void) {
        change(&state)
        onChange?()
        let snapshot = state
        let url = fileURL
        Task.detached(priority: .utility) {
            if let data = try? AppStore.encoder.encode(snapshot) {
                try? data.write(to: url, options: [.atomic, .completeFileProtection])
            }
        }
    }

    // MARK: - Leitura

    var profile: Profile? { state.profile }

    var allFoods: [Food] { FoodDatabase.builtIn + state.customFoods.values.sorted { $0.name < $1.name } }

    var foodsById: [String: Food] {
        var out = Dictionary(uniqueKeysWithValues: FoodDatabase.builtIn.map { ($0.id, $0) })
        for (id, f) in state.customFoods { out[id] = f }
        return out
    }

    func entries(on date: String) -> [DiaryEntry] { state.entries.filter { $0.date == date } }

    func totals(on date: String) -> Nutrients { Diary.totals(entries(on: date), foods: foodsById) }

    var sortedWeights: [WeightEntry] { state.weights.sorted { $0.date < $1.date } }

    var trendWeight: Double? { WeightMath.trend(state.weights).last?.kg }

    /// kcal por dia registrado, para o gasto adaptativo.
    var intakeByDate: [String: Double] {
        let foods = foodsById
        var byDate: [String: [DiaryEntry]] = [:]
        for e in state.entries { byDate[e.date, default: []].append(e) }
        return byDate.mapValues { Diary.totals($0, foods: foods)[.kcal] ?? 0 }
    }

    var adaptive: WeightMath.Adaptive {
        WeightMath.adaptiveTdee(weights: state.weights, intakeByDate: intakeByDate, today: DayKey.today)
    }

    /// Metas do dia, recalculadas sempre que o peso, o perfil ou o diário mudam.
    var targets: Targets? {
        guard let p = state.profile else { return nil }
        return Targets.compute(p, adaptiveTdee: adaptive.tdee)
    }

    func dayTargets(on date: String) -> (kcal: Int, carbs: Int)? {
        guard let p = state.profile, let t = targets else { return nil }
        return t.forDay(p, isTrainingDay: state.trainingDays.contains(date))
    }

    // MARK: - Alterações

    func saveProfile(_ p: Profile) { mutate { $0.profile = p } }

    func setHealthSync(_ on: Bool) { mutate { $0.healthSync = on } }

    func setAutoWeight(_ on: Bool) { mutate { $0.autoWeightFromLog = on } }

    func markHealthSynced() { mutate { $0.lastHealthSync = .now } }

    @discardableResult
    func addFood(_ draft: FoodDraft, source: FoodSource) -> Food {
        let food = Food(name: draft.name, brand: draft.brand, barcode: draft.barcode, source: source,
                        kind: .food, per100g: draft.per100g, servingGrams: draft.servingGrams,
                        servingDescription: draft.servingDescription)
        mutate { $0.customFoods[food.id] = food }
        return food
    }

    func deleteFood(_ id: String) {
        mutate { s in
            if s.entries.contains(where: { $0.foodId == id }) {
                s.customFoods[id]?.archived = true // continua valendo no histórico
            } else {
                s.customFoods[id] = nil
            }
        }
    }

    func food(barcode: String) -> Food? {
        state.customFoods.values.first { $0.barcode == barcode && $0.archived != true }
    }

    func addEntry(date: String, meal: Meal, foodId: String, grams: Double, note: String? = nil) {
        mutate { $0.entries.append(DiaryEntry(date: date, meal: meal, foodId: foodId, grams: grams, note: note)) }
    }

    func updateEntry(_ e: DiaryEntry) {
        mutate { s in
            if let i = s.entries.firstIndex(where: { $0.id == e.id }) { s.entries[i] = e }
        }
    }

    func removeEntry(_ id: String) { mutate { $0.entries.removeAll { $0.id == id } } }

    func copyMeal(_ meal: Meal, from: String, to: String) {
        let items = entries(on: from).filter { $0.meal == meal }
        mutate { s in
            for e in items { s.entries.append(DiaryEntry(date: to, meal: meal, foodId: e.foodId, grams: e.grams, note: e.note)) }
        }
    }

    func toggleFavorite(_ id: String) {
        mutate { s in
            if let i = s.favorites.firstIndex(of: id) { s.favorites.remove(at: i) } else { s.favorites.append(id) }
        }
    }

    func setTrainingDay(_ date: String, _ on: Bool) {
        mutate { s in
            if on { s.trainingDays.insert(date) } else { s.trainingDays.remove(date) }
        }
    }

    /// Pesagem feita no app (uma por dia). Atualiza o peso do perfil e, com ele, as metas.
    func logWeight(_ kg: Double, date: String, source: WeightEntry.Source = .app) {
        mutate { s in
            s.weights.removeAll { $0.date == date }
            s.weights.append(WeightEntry(date: date, kg: kg, source: source))
        }
        applyLatestWeightToProfile()
    }

    func removeWeight(_ date: String) {
        mutate { $0.weights.removeAll { $0.date == date } }
        applyLatestWeightToProfile()
    }

    /// Junta as pesagens lidas do Apple Saúde e recalcula tudo.
    func mergeHealthWeights(_ health: [WeightEntry]) {
        mutate { $0.weights = WeightMath.merge(local: $0.weights, health: health) }
        applyLatestWeightToProfile()
    }

    /// O peso do perfil segue o peso de tendência (média móvel), que ignora oscilações de água e sal.
    func applyLatestWeightToProfile() {
        guard state.autoWeightFromLog, var p = state.profile, let trend = trendWeight else { return }
        let rounded = (trend * 10).rounded() / 10
        guard abs(p.weightKg - rounded) >= 0.05 else { return }
        p.weightKg = rounded
        mutate { $0.profile = p }
    }

    func resetAll() { mutate { $0 = PersistedState() } }

    // MARK: - Backup

    /// Conteúdo do backup: tudo menos o acesso à pasta (que só vale neste aparelho).
    func backupData() throws -> Data {
        var s = state
        s.backupBookmark = nil
        return try AppStore.encoder.encode(s)
    }

    /// Restaura um backup mantendo a pasta de backup deste aparelho.
    func restore(from data: Data) throws {
        var s = try AppStore.decoder.decode(PersistedState.self, from: data)
        s.backupBookmark = state.backupBookmark
        s.backupFolderName = state.backupFolderName
        s.lastBackupAt = state.lastBackupAt
        mutate { $0 = s }
    }

    func setBackupFolder(bookmark: Data?, name: String?) {
        mutate {
            $0.backupBookmark = bookmark
            $0.backupFolderName = name
        }
    }

    func setAutoBackup(_ on: Bool) { mutate { $0.autoBackup = on } }

    /// Sem disparar outro backup (evita ciclo).
    func markBackedUp() {
        state.lastBackupAt = .now
        let snapshot = state
        let url = fileURL
        Task.detached(priority: .utility) {
            if let data = try? AppStore.encoder.encode(snapshot) { try? data.write(to: url, options: .atomic) }
        }
    }

    /// Alteração genérica de configurações simples.
    func update(_ change: (inout PersistedState) -> Void) { mutate(change) }

    func setMode(_ m: AppMode) { mutate { $0.appMode = m } }

    // MARK: - Treino

    var exercisesById: [String: Exercise] {
        var out = Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) })
        for (id, e) in state.customExercises { out[id] = e }
        return out
    }

    var allExercises: [Exercise] { TrainingLibrary.exercises + state.customExercises.values }

    var finishedWorkouts: [Workout] {
        state.workouts.filter { $0.endedAt != nil }.sorted { $0.startedAt > $1.startedAt }
    }

    var sortedRoutines: [Routine] { state.routines.values.sorted { ($0.folder ?? "", $0.name) < ($1.folder ?? "", $1.name) } }

    func addCustomExercise(_ e: Exercise) { mutate { $0.customExercises[e.id] = e } }

    func saveRoutine(_ r: Routine) { mutate { $0.routines[r.id] = r } }

    func deleteRoutine(_ id: String) { mutate { $0.routines[id] = nil } }

    func addProgram(_ p: Program) {
        mutate { s in
            for day in p.routines {
                var r = Routine(name: day.name, exercises: day.exercises, folder: p.name)
                r.exercises = r.exercises.map { var x = $0; x.uid = UUID().uuidString; return x }
                s.routines[r.id] = r
            }
        }
    }

    func startWorkout(_ w: Workout) { mutate { $0.activeWorkout = w } }

    func updateActiveWorkout(_ change: (inout Workout) -> Void) {
        guard var w = state.activeWorkout else { return }
        change(&w)
        mutate { $0.activeWorkout = w }
    }

    /// Conclui o treino: remove séries vazias e exercícios sem nada feito.
    func finishWorkout() -> Workout? {
        guard var w = state.activeWorkout else { return nil }
        w.endedAt = ISODate.string(.now)
        w.exercises = w.exercises.compactMap { e in
            var e = e
            e.sets = e.sets.filter(\.done)
            return e.sets.isEmpty ? nil : e
        }
        mutate {
            $0.activeWorkout = nil
            if !w.exercises.isEmpty { $0.workouts.append(w) }
            // Marca o dia como de treino (ciclo de carboidrato da dieta).
            $0.trainingDays.insert(w.day)
        }
        return w.exercises.isEmpty ? nil : w
    }

    func discardWorkout() { mutate { $0.activeWorkout = nil } }

    func deleteWorkout(_ id: String) { mutate { $0.workouts.removeAll { $0.id == id } } }

    // MARK: - Suplementação

    var activeSupplements: [Supplement] {
        state.supplements.values.filter { $0.archived != true }.sorted { ($0.kind.rawValue, $0.name) < ($1.kind.rawValue, $1.name) }
    }

    func saveSupplement(_ s: Supplement) { mutate { $0.supplements[s.id] = s } }

    func deleteSupplement(_ id: String) {
        mutate { s in
            if s.supplementLog.values.contains(where: { ($0[id] ?? 0) > 0 }) {
                s.supplements[id]?.archived = true // mantém o histórico
            } else {
                s.supplements[id] = nil
            }
        }
    }

    func setTaken(_ id: String, doses: Int, on day: String) {
        mutate { s in
            var dayLog = s.supplementLog[day] ?? [:]
            dayLog[id] = doses > 0 ? doses : nil
            s.supplementLog[day] = dayLog.isEmpty ? nil : dayLog
        }
    }

    // MARK: - Importação do Hevy

    struct HevySummary {
        var newWorkouts = 0
        var updatedWorkouts = 0
        var newRoutines = 0
        var weights = 0
        var bodyFat: Double?
    }

    /// Junta treinos, rotinas e medidas exportados do Hevy. Reimportar não duplica (ids estáveis).
    @discardableResult
    func importHevy(_ r: HevyImport.Result, makeRoutines: Bool) -> HevySummary {
        var sum = HevySummary()
        mutate { s in
            for e in r.customExercises where s.customExercises[e.id] == nil { s.customExercises[e.id] = e }
            var index = Dictionary(uniqueKeysWithValues: s.workouts.enumerated().map { ($1.id, $0) })
            for w in r.workouts {
                if let i = index[w.id] {
                    s.workouts[i] = w
                    sum.updatedWorkouts += 1
                } else {
                    index[w.id] = s.workouts.count
                    s.workouts.append(w)
                    s.trainingDays.insert(w.day)
                    sum.newWorkouts += 1
                }
            }
            if makeRoutines {
                let names = Set(s.routines.values.map(\.name))
                for rt in r.routines where s.routines[rt.id] == nil && !names.contains(rt.name) {
                    s.routines[rt.id] = rt
                    sum.newRoutines += 1
                }
            }
            // Pesagens: o Hevy só entra nos dias sem pesagem no app/Saúde.
            let days = Set(s.weights.map(\.date))
            for m in r.measurements {
                if let kg = m.weightKg, kg > 0, !days.contains(m.date) {
                    s.weights.append(WeightEntry(date: m.date, kg: kg, source: .app))
                    sum.weights += 1
                }
            }
            // % de gordura mais recente vai para o perfil (fórmula Katch-McArdle do gasto).
            if let last = r.measurements.last(where: { $0.fatPercent != nil }), let pct = last.fatPercent, (3...60).contains(pct) {
                s.profile?.bodyFatPct = pct
                sum.bodyFat = pct
            }
        }
        applyLatestWeightToProfile()
        return sum
    }
}
