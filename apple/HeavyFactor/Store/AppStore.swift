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
    }
}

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

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private func mutate(_ change: (inout PersistedState) -> Void) {
        change(&state)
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
}
