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
    /// Pratos salvos (combos de vários alimentos registrados de uma vez).
    var savedMeals: [String: SavedMeal] = [:]
    /// Passos por dia vindos do Atalhos (quando o app não fala direto com o Saúde).
    var stepsLog: [String: Int] = [:]
    /// Água bebida por dia, em ml.
    var waterLog: [String: Int] = [:]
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

    // Coach semanal (estilo MacroFactor)
    var checkIns: [CheckIn] = []
    var bodyFatLog: [BodyFatReading] = []
    var measurements: [BodyMeasurement] = []
    var goalHistory: [GoalPeriod] = []
    /// Gasto dinâmico (aprende com o diário e o peso). Desligado = só a fórmula.
    var expenditureDynamic = true
    /// Totais por dia importados do MacroFactor (dias sem diário aqui). Contam no gasto e na exportação.
    var importedIntake: [String: Nutrients] = [:]
    /// Gasto diário calculado pelo MacroFactor: o app continua a partir dele.
    var importedExpenditure: [String: Int] = [:]

    // Lista de compras da semana e as semanas concluídas (com os preços pagos).
    var shoppingList: ShoppingList?
    var shoppingHistory: [ShoppingWeek] = []

    /// Rendimento medido pela pessoa (pronto ÷ cru), por alimento e preparo ("roasted": 0.7).
    var cookingFactors: [String: Preparation.Measured] = [:]

    /// Whey de reserva no fim do dia (mesmo campo no app Expo e no conector).
    var proteinTopUp = ProteinTopUpSettings()

    /// Limite diário de sódio em mg (mesmo campo no app Expo e no conector; padrão 2.000, OMS/ANVISA).
    var sodiumLimitMg = Sodium.defaultLimit

    // Conector do Claude: cópia opcional dos dados no Supabase (só local, não vai junto).
    var cloud = CloudSettings()

    init() {}

    // Campos que faltarem num arquivo antigo ficam com o valor padrão (nada se perde ao atualizar o app).
    // Um campo ilegível não apaga os outros: fica no padrão e o nome vai para `decodeFailures`.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let failures = decoder.userInfo[.decodeFailures] as? DecodeFailures
        func get<T: Decodable>(_ type: T.Type, _ key: CodingKeys) -> T? {
            do { return try c.decodeIfPresent(T.self, forKey: key) } catch {
                failures?.keys.insert(key.stringValue)
                return nil
            }
        }
        profile = get(Profile.self, .profile)
        customFoods = get([String: Food].self, .customFoods) ?? [:]
        entries = get([DiaryEntry].self, .entries) ?? []
        weights = get([WeightEntry].self, .weights) ?? []
        favorites = get([String].self, .favorites) ?? []
        savedMeals = get([String: SavedMeal].self, .savedMeals) ?? [:]
        stepsLog = get([String: Int].self, .stepsLog) ?? [:]
        waterLog = get([String: Int].self, .waterLog) ?? [:]
        // O app Expo guarda os dias de treino como objeto {"2026-12-17": true}.
        if let list = try? c.decodeIfPresent(Set<String>.self, forKey: .trainingDays) {
            trainingDays = list
        } else if let obj = try? c.decodeIfPresent([String: Bool].self, forKey: .trainingDays) {
            trainingDays = Set(obj.filter(\.value).keys)
        } else if c.contains(.trainingDays) {
            failures?.keys.insert(CodingKeys.trainingDays.stringValue)
        }
        healthSync = get(Bool.self, .healthSync) ?? false
        lastHealthSync = get(Date.self, .lastHealthSync)
        autoWeightFromLog = get(Bool.self, .autoWeightFromLog) ?? true
        workouts = get([Workout].self, .workouts) ?? []
        routines = get([String: Routine].self, .routines) ?? [:]
        customExercises = get([String: Exercise].self, .customExercises) ?? [:]
        activeWorkout = get(Workout.self, .activeWorkout)
        workoutsToHealth = get(Bool.self, .workoutsToHealth) ?? true
        supplements = get([String: Supplement].self, .supplements) ?? [:]
        supplementLog = get(SupplementLog.self, .supplementLog) ?? [:]
        appMode = get(AppMode.self, .appMode) ?? .dieta
        backupBookmark = get(Data.self, .backupBookmark)
        backupFolderName = get(String.self, .backupFolderName)
        autoBackup = get(Bool.self, .autoBackup) ?? true
        lastBackupAt = get(Date.self, .lastBackupAt)
        checkIns = get([CheckIn].self, .checkIns) ?? []
        bodyFatLog = get([BodyFatReading].self, .bodyFatLog) ?? []
        measurements = get([BodyMeasurement].self, .measurements) ?? []
        goalHistory = get([GoalPeriod].self, .goalHistory) ?? []
        expenditureDynamic = get(Bool.self, .expenditureDynamic) ?? true
        importedIntake = get([String: Nutrients].self, .importedIntake) ?? [:]
        importedExpenditure = get([String: Int].self, .importedExpenditure) ?? [:]
        shoppingList = get(ShoppingList.self, .shoppingList)
        shoppingHistory = get([ShoppingWeek].self, .shoppingHistory) ?? []
        cookingFactors = get([String: Preparation.Measured].self, .cookingFactors) ?? [:]
        proteinTopUp = get(ProteinTopUpSettings.self, .proteinTopUp) ?? ProteinTopUpSettings()
        sodiumLimitMg = Sodium.limit(get(Int.self, .sodiumLimitMg))
        cloud = get(CloudSettings.self, .cloud) ?? CloudSettings()
    }
}

/// Configuração do conector do Claude (fica só no aparelho).
struct CloudSettings: Codable, Equatable {
    var enabled = false
    var projectURL = ""
    var anonKey = ""
    var email = ""
    var userId: String?
    /// `updated_at` da linha como o servidor devolveu no último envio: se mudar, o Claude gravou algo.
    var lastRemoteStamp: String?
    var lastSyncAt: Date?
}

/// Caixa para o decoder anotar os campos que não conseguiu ler.
final class DecodeFailures: @unchecked Sendable { var keys = Set<String>() }

extension CodingUserInfoKey {
    static let decodeFailures = CodingUserInfoKey(rawValue: "decodeFailures")!
}

enum AppMode: String, Codable { case dieta, treino }

@MainActor
@Observable
final class AppStore {
    private(set) var state: PersistedState
    private let fileURL: URL
    /// Modo de prints do CI: dados de exemplo só na memória, nada é gravado.
    private var readOnly = false

    init(demo: PersistedState) {
        fileURL = AppStore.defaultURL
        state = demo
        readOnly = true
    }

    init(fileURL: URL? = nil) {
        let url = fileURL ?? AppStore.defaultURL
        self.fileURL = url
        if let data = try? Data(contentsOf: url),
           let decoded = try? AppStore.decoder.decode(PersistedState.self, from: data) {
            state = decoded
        } else {
            state = PersistedState()
        }
        if fileURL == nil { AppStore.removeOldTBCACache() }
    }

    /// Instância única do app (as ações do Atalhos usam a mesma da tela).
    static let shared = ScreenshotMode.isOn ? AppStore(demo: ScreenshotMode.demoState()) : AppStore()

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
        d.dateDecodingStrategy = FlexibleDate.strategy
        return d
    }()

    /// Avisado a cada alteração (o backup automático usa para agendar a cópia).
    @ObservationIgnored var onChange: (() -> Void)?

    /// Muda a cada alteração: as contas derivadas (metas, gasto, recordes) são refeitas só quando ela muda.
    private(set) var revision = 0
    @ObservationIgnored private var memoRevision = -1
    @ObservationIgnored private var memoStore: [String: Any] = [:]
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    private func mutate(_ change: (inout PersistedState) -> Void) {
        change(&state)
        revision &+= 1
        onChange?()
        scheduleSave()
    }

    /// Grava no disco 0,4 s depois da última alteração (digitar uma série não regrava tudo a cada tecla).
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            self.writeNow()
        }
    }

    /// Grava já (ao sair do app).
    func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        writeNow()
    }

    private func writeNow() {
        if readOnly { return }
        let snapshot = state
        let url = fileURL
        Task.detached(priority: .utility) {
            if let data = try? AppStore.encoder.encode(snapshot) {
                try? data.write(to: url, options: [.atomic, .completeFileProtection])
            }
        }
    }

    /// Guarda o resultado de uma conta até a próxima alteração (ou até virar o dia, se `daily`).
    private func memo<T>(_ key: String, daily: Bool = false, _ make: () -> T) -> T {
        if memoRevision != revision {
            memoStore.removeAll(keepingCapacity: true)
            memoRevision = revision
        }
        let k = daily ? key + DayKey.today : key
        // Procura pela chave: um `nil` guardado (ex.: metas sem perfil) também é resultado válido.
        // (Com `memoStore[k] as? T` e T opcional, a chave ausente virava `nil` e a conta nunca rodava.)
        if let i = memoStore.index(forKey: k), let v = memoStore[i].value as? T { return v }
        let v = make()
        memoStore[k] = v
        return v
    }

    // MARK: - Leitura

    var profile: Profile? { state.profile }

    var allFoods: [Food] { memo("allFoods") {
        // Alimento da base editado pela pessoa fica em customFoods com o mesmo id: mostra só a versão editada.
        FoodDatabase.builtIn.filter { state.customFoods[$0.id] == nil }
            + state.customFoods.values.sorted { $0.name < $1.name }
    }}

    var foodsById: [String: Food] { memo("foodsById") {
        var out = Dictionary(uniqueKeysWithValues: FoodDatabase.builtIn.map { ($0.id, $0) })
        for (id, f) in state.customFoods { out[id] = f }
        return out
    }}

    func entries(on date: String) -> [DiaryEntry] { state.entries.filter { $0.date == date } }

    /// Totais do dia. Sem nada no diário daqui, vale o que veio do MacroFactor para esse dia.
    func totals(on date: String) -> Nutrients {
        let items = entries(on: date)
        if items.isEmpty, let imported = state.importedIntake[date] { return imported }
        return Diary.totals(items, foods: foodsById)
    }

    /// Dia com dados importados do MacroFactor e sem alimentos no diário daqui.
    func importedTotals(on date: String) -> Nutrients? {
        entries(on: date).isEmpty ? state.importedIntake[date] : nil
    }

    var sortedWeights: [WeightEntry] { memo("sortedWeights") { state.weights.sorted { $0.date < $1.date } }}

    var trendWeight: Double? { memo("trendWeight") { WeightMath.trend(state.weights).last?.kg }}

    /// kcal por dia registrado, para o gasto adaptativo.
    var intakeByDate: [String: Double] { memo("intakeByDate") {
        let foods = foodsById
        var byDate: [String: [DiaryEntry]] = [:]
        for e in state.entries { byDate[e.date, default: []].append(e) }
        var out = byDate.mapValues { Diary.totals($0, foods: foods)[.kcal] ?? 0 }
        // Dias importados do MacroFactor valem onde o diário daqui está vazio.
        for (d, n) in state.importedIntake where out[d] == nil { out[d] = n[.kcal] ?? 0 }
        return out
    }}

    /// Gasto diário: começa na fórmula e aprende com o diário e o peso (atualiza um pouco por dia).
    var expenditure: ExpenditureEstimate? { memo("expenditure", daily: true) {
        guard let p = state.profile else { return nil }
        let formula = TargetsMath.formulaTdee(p)
        if !state.expenditureDynamic {
            return ExpenditureEstimate(tdee: Int(formula.rounded()), formulaTdee: Int(formula.rounded()), series: [],
                                       loggedDays: 0, weighIns: 0, avgIntake: nil, weeklyChangeKg: 0, updatedDays: 0)
        }
        return Expenditure.estimate(weights: state.weights, intakeByDate: intakeByDate, today: DayKey.today, startTdee: formula,
                                    seed: state.importedExpenditure)
    }}

    var lastCheckIn: CheckIn? { memo("lastCheckIn") { state.checkIns.max { $0.date < $1.date } }}

    var sortedCheckIns: [CheckIn] { state.checkIns.sorted { $0.date > $1.date } }

    /// Tendência no dia (para projetar uma medição de gordura antiga).
    func trendWeight(on day: String) -> Double? {
        WeightMath.trend(state.weights.filter { $0.date <= day }).last?.kg
    }

    /// % de gordura de agora: medições recentes, ou a última projetada pela mudança de peso.
    var bodyFatNow: (pct: Double?, source: CheckIn.BodyFatSource) { memo("bodyFatNow", daily: true) {
        guard let p = state.profile else { return (nil, .unknown) }
        return Coach.estimateBodyFat(readings: state.bodyFatLog, trendWeightKg: trendWeight ?? p.weightKg,
                                     weightOn: { self.trendWeight(on: $0) }, previous: lastCheckIn, profile: p, today: DayKey.today)
    }}

    /// Metas do dia: fixas desde o último check-in (como no MacroFactor). Antes do primeiro, seguem o gasto atual.
    var targets: Targets? { memo("targets", daily: true) {
        guard let p = state.profile else { return nil }
        if let c = lastCheckIn { return Coach.targets(profile: p, last: c) }
        guard let e = expenditure else { return nil }
        return Coach.liveTargets(profile: p, expenditure: e, weightKg: trendWeight ?? p.weightKg, bodyFatPct: bodyFatNow.pct)
    }}

    private var firstDataDate: String? {
        (state.weights.map(\.date) + state.entries.map(\.date)).min()
    }

    var checkInDue: Bool {
        Coach.isDue(last: lastCheckIn, firstDataDate: firstDataDate, weekday: state.profile?.checkInWeekday, today: DayKey.today)
    }

    var daysUntilCheckIn: Int? {
        guard let last = lastCheckIn else { return nil }
        return Coach.daysUntilCheckIn(last: last, weekday: state.profile?.checkInWeekday, today: DayKey.today)
    }

    /// Resultado do check-in de hoje, sem salvar (a tela mostra antes de aplicar).
    func previewCheckIn(extraBodyFat: Double? = nil) -> CheckIn? {
        guard let p = state.profile, let e = expenditure else { return nil }
        let today = DayKey.today
        let previous = state.checkIns.filter { $0.date < today }.max { $0.date < $1.date }
        var readings = state.bodyFatLog
        if let bf = extraBodyFat { readings.removeAll { $0.date == today }; readings.append(BodyFatReading(date: today, pct: bf)) }
        let weight = trendWeight ?? p.weightKg
        let bf = Coach.estimateBodyFat(readings: readings, trendWeightKg: weight, weightOn: { self.trendWeight(on: $0) },
                                       previous: previous, profile: p, today: today)
        return Coach.checkIn(profile: p, expenditure: e, trendWeightKg: weight, bodyFat: bf, previous: previous, today: today)
    }

    /// Salva o check-in: as metas da semana passam a ser as dele.
    func applyCheckIn(_ c: CheckIn, bodyFatMeasured: Double? = nil) {
        if let bf = bodyFatMeasured { logBodyFat(bf, date: c.date) }
        mutate { s in
            s.checkIns.removeAll { $0.date == c.date }
            s.checkIns.append(c)
            if s.goalHistory.isEmpty, let p = s.profile {
                s.goalHistory.append(GoalPeriod(start: c.date, goal: p.goal, startWeightKg: c.trendWeightKg,
                                                goalWeightKg: p.goalWeightKg, weeklyRatePct: c.weeklyRatePct))
            }
        }
    }

    func deleteCheckIn(_ date: String) { mutate { $0.checkIns.removeAll { $0.date == date } } }

    // MARK: Gordura e medidas

    func logBodyFat(_ pct: Double, date: String, source: BodyFatReading.Source = .app) {
        mutate { s in
            s.bodyFatLog.removeAll { $0.date == date }
            s.bodyFatLog.append(BodyFatReading(date: date, pct: pct, source: source))
            s.bodyFatLog.sort { $0.date < $1.date }
        }
    }

    func removeBodyFat(_ date: String) { mutate { $0.bodyFatLog.removeAll { $0.date == date } } }

    /// Medições de gordura do Apple Saúde (balança de bioimpedância): o Saúde vence no mesmo dia.
    func mergeHealthBodyFat(_ readings: [BodyFatReading]) {
        guard !readings.isEmpty else { return }
        var byDay = Dictionary(state.bodyFatLog.map { ($0.date, $0) }, uniquingKeysWith: { _, b in b })
        for r in readings { byDay[r.date] = r }
        let merged = byDay.values.sorted { $0.date < $1.date }
        guard merged != state.bodyFatLog else { return }
        mutate { $0.bodyFatLog = merged }
    }

    /// Passos diários do Apple Saúde: o Saúde vence no mesmo dia; só grava se algo mudou.
    func mergeHealthSteps(_ days: [String: Int]) {
        let changed = days.filter { state.stepsLog[$0.key] != $0.value }
        guard !changed.isEmpty else { return }
        mutate { s in for (day, n) in changed { s.stepsLog[day] = n } }
    }

    func saveMeasurement(_ m: BodyMeasurement) {
        mutate { s in
            s.measurements.removeAll { $0.date == m.date }
            if !m.cm.isEmpty { s.measurements.append(m) }
            s.measurements.sort { $0.date < $1.date }
        }
    }

    func removeMeasurement(_ date: String) { mutate { $0.measurements.removeAll { $0.date == date } } }

    // MARK: Exportação

    /// Planilha com as mesmas abas da exportação do MacroFactor (mais os check-ins).
    func exportSpreadsheet(steps: [String: Int]) -> Data {
        let foods = foodsById
        var byDate: [String: [DiaryEntry]] = [:]
        for e in state.entries { byDate[e.date, default: []].append(e) }
        var daily = byDate.mapValues { Diary.totals($0, foods: foods) }
        for (d, n) in state.importedIntake where daily[d] == nil { daily[d] = n }
        let input = DataExport.Input(dailyNutrients: daily, weights: state.weights, bodyFat: state.bodyFatLog,
                                     measurements: state.measurements, expenditure: expenditure?.series ?? [],
                                     steps: steps, checkIns: state.checkIns)
        return XLSXWriter.data(DataExport.sheets(input))
    }

    func dayTargets(on date: String) -> (kcal: Int, carbs: Int)? {
        guard let p = state.profile, let t = targets else { return nil }
        return t.forDay(p, isTrainingDay: state.trainingDays.contains(date))
    }

    // MARK: - Alterações

    func saveProfile(_ p: Profile) {
        let old = state.profile
        mutate { s in
            s.profile = p
            // Mudou o objetivo ou o alvo: abre um novo período no histórico de metas.
            guard let old, old.goal != p.goal || old.goalWeightKg != p.goalWeightKg || old.weeklyRatePct != p.weeklyRatePct else { return }
            let today = DayKey.today
            let weight = WeightMath.trend(s.weights).last?.kg ?? p.weightKg
            let period = GoalPeriod(start: today, goal: p.goal, startWeightKg: (weight * 10).rounded() / 10,
                                    goalWeightKg: p.goalWeightKg, weeklyRatePct: Coach.rate(p, weightKg: weight).pct)
            s.goalHistory.removeAll { $0.start == today }
            s.goalHistory.append(period)
        }
    }

    func setHealthSync(_ on: Bool) { mutate { $0.healthSync = on } }

    func setAutoWeight(_ on: Bool) { mutate { $0.autoWeightFromLog = on } }

    func markHealthSynced() { mutate { $0.lastHealthSync = .now } }

    func saveFood(_ f: Food) { mutate { $0.customFoods[f.id] = f } }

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

    func addEntry(date: String, meal: Meal, foodId: String, grams: Double, note: String? = nil,
                  portion: String? = nil, quantity: Double? = nil) {
        var e = DiaryEntry(date: date, meal: meal, foodId: foodId, grams: grams, note: note)
        e.portion = portion
        e.quantity = quantity
        mutate { $0.entries.append(e) }
    }

    func updateEntry(_ e: DiaryEntry) {
        mutate { s in
            if let i = s.entries.firstIndex(where: { $0.id == e.id }) { s.entries[i] = e }
        }
    }

    func removeEntry(_ id: String) { mutate { $0.entries.removeAll { $0.id == id } } }

    /// Remove o cache da TBCA que versões antigas baixavam (a TBCA saiu do app).
    private static func removeOldTBCACache() {
        let url = AppStore.defaultURL.deletingLastPathComponent().appendingPathComponent("tbca-foods.json")
        try? FileManager.default.removeItem(at: url)
        UserDefaults.standard.removeObject(forKey: "tbca.complete")
    }

    // MARK: Pratos salvos

    /// Passos do dia (substitui: o Atalhos manda o total do dia).
    func logSteps(_ steps: Int, on day: String) { mutate { $0.stepsLog[day] = max(0, steps) } }

    /// Soma (ou tira, com valor negativo) água no dia; nunca fica abaixo de zero.
    func addWater(_ ml: Int, on day: String) {
        mutate { s in
            let total = max(0, (s.waterLog[day] ?? 0) + ml)
            s.waterLog[day] = total > 0 ? total : nil
        }
    }

    /// Bebidas do diário que contam como água (refrigerante, café, chá, suco, leite…), pelo teor de água de cada uma.
    func drinks(on day: String) -> [BeverageWater.Drink] {
        let foods = foodsById
        return BeverageWater.drinks(entries(on: day)) { foods[$0]?.name }
    }

    /// Água do dia: a registrada nos botões mais a das bebidas do diário.
    func waterTotal(on day: String) -> Int {
        (state.waterLog[day] ?? 0) + Int(drinks(on: day).reduce(0) { $0 + $1.ml }.rounded())
    }

    /// Meta de água do dia: dia de treino conta quando há treino concluído ou o dia está marcado como treino.
    func waterGoal(on day: String) -> Int? {
        guard let p = profile else { return nil }
        let trained = state.trainingDays.contains(day) || state.workouts.contains { $0.endedAt != nil && $0.day == day }
        return WaterGoal.ml(weightKg: p.weightKg, sex: p.sex, trainingDay: trained)
    }

    func saveMeal(_ m: SavedMeal) { mutate { $0.savedMeals[m.id] = m } }

    /// Guarda (ou apaga, com nil) o rendimento medido de um alimento num preparo.
    func setCookingFactor(foodId: String, prep: Preparation, factor: Double?) {
        mutate { s in
            var own = s.cookingFactors[foodId] ?? [:]
            own[prep.rawValue] = factor.flatMap { $0 > 0 ? $0 : nil }
            s.cookingFactors[foodId] = own.isEmpty ? nil : own
        }
    }

    /// Medidas "g pronto – …" do alimento, com os fatores medidos.
    func preparationPortions(for food: Food) -> [FoodPortion] {
        Preparation.portions(for: food, measured: state.cookingFactors[food.id] ?? [:])
    }

    func deleteSavedMeal(_ id: String) { mutate { $0.savedMeals[id] = nil } }

    // MARK: Lista de compras

    /// Gera (ou atualiza) a lista pelos pratos × vezes; mantém itens à mão, marcados e preços.
    func generateShoppingList(plan: [ShoppingPlanMeal]) {
        let foods = foodsById
        mutate { s in
            s.shoppingList = Shopping.regenerate(s.shoppingList, plan: plan, meals: s.savedMeals, foods: foods, startDate: DayKey.today)
        }
    }

    func saveShoppingItem(_ item: ShoppingListItem) {
        mutate { s in
            var list = s.shoppingList ?? ShoppingList(startDate: DayKey.today)
            list.items[item.id] = item
            s.shoppingList = list
        }
    }

    func removeShoppingItem(_ id: String) { mutate { $0.shoppingList?.items[id] = nil } }

    func uncheckAllShopping() {
        mutate { s in
            guard var list = s.shoppingList else { return }
            for k in list.items.keys { list.items[k]?.checked = false }
            s.shoppingList = list
        }
    }

    /// Guarda a semana no histórico e deixa a lista vazia, com o mesmo plano.
    func closeShoppingWeek() {
        mutate { s in
            guard let list = s.shoppingList, !list.items.isEmpty else { return }
            let r = Shopping.closeWeek(list, closedAt: DayKey.today, id: UUID().uuidString)
            s.shoppingHistory.append(r.week)
            s.shoppingList = r.next
        }
    }

    func deleteShoppingWeek(_ id: String) { mutate { $0.shoppingHistory.removeAll { $0.id == id } } }

    /// Registra o prato inteiro na refeição (multiplicado por `scale`).
    func logSavedMeal(_ m: SavedMeal, date: String, meal: Meal, scale: Double = 1) {
        let items = m.entries(date: date, meal: meal, scale: scale)
        mutate { s in
            s.entries.append(contentsOf: items)
            s.savedMeals[m.id]?.lastUsedAt = Date()
        }
    }

    func copyMeal(_ meal: Meal, from: String, to: String) {
        let items = entries(on: from).filter { $0.meal == meal }
        mutate { s in
            for e in items {
                var c = DiaryEntry(date: to, meal: meal, foodId: e.foodId, grams: e.grams, note: e.note)
                c.portion = e.portion
                c.quantity = e.quantity
                s.entries.append(c)
            }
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
    func backupData() throws -> Data { try AppStore.backupData(of: state) }

    nonisolated static func backupData(of state: PersistedState) throws -> Data {
        var s = state
        s.backupBookmark = nil
        return try encoder.encode(s)
    }

    /// Restaura um backup mantendo a pasta de backup deste aparelho.
    func restore(from data: Data) throws {
        var s = try AppStore.decoder.decode(PersistedState.self, from: data)
        s.backupBookmark = state.backupBookmark
        s.backupFolderName = state.backupFolderName
        s.lastBackupAt = state.lastBackupAt
        s.cloud = state.cloud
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
        writeNow()
    }

    /// Alteração genérica de configurações simples.
    func update(_ change: (inout PersistedState) -> Void) { mutate(change) }

    func setMode(_ m: AppMode) { mutate { $0.appMode = m } }

    // MARK: - Treino

    var exercisesById: [String: Exercise] { memo("exercisesById") {
        var out = Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) })
        for (id, e) in state.customExercises { out[id] = e }
        return out
    }}

    var allExercises: [Exercise] { TrainingLibrary.exercises + state.customExercises.values }

    var finishedWorkouts: [Workout] { memo("finishedWorkouts") {
        state.workouts.filter { $0.endedAt != nil }.sorted { $0.startedAt > $1.startedAt }
    }}

    var sortedRoutines: [Routine] { memo("sortedRoutines") {
        state.routines.values.sorted { ($0.folder ?? "", $0.order ?? Int.max, $0.name) < ($1.folder ?? "", $1.order ?? Int.max, $1.name) }
    }}

    func reorderRoutines(_ ids: [String]) {
        mutate { s in
            for (i, id) in ids.enumerated() { s.routines[id]?.order = i }
        }
    }

    func addCustomExercise(_ e: Exercise) { mutate { $0.customExercises[e.id] = e } }

    func saveRoutine(_ r: Routine) { mutate { $0.routines[r.id] = r } }

    func deleteRoutine(_ id: String) { mutate { $0.routines[id] = nil } }

    /// Renomeia uma pasta de rotinas (nil = "Minhas rotinas", as sem pasta).
    func renameRoutineFolder(_ old: String?, to new: String) {
        mutate { s in
            for (id, r) in s.routines where r.folder == old { s.routines[id]?.folder = new }
        }
    }

    func addProgram(_ p: Program) {
        mutate { s in
            for day in p.routines {
                var r = Routine(name: day.name, exercises: day.exercises, folder: p.name)
                r.exercises = r.exercises.map { var x = $0; x.uid = UUID().uuidString; return x }
                s.routines[r.id] = r
            }
        }
    }

    func startWorkout(_ w: Workout) {
        var ready = WorkoutPrefs.bool(WorkoutPrefs.warmupCalc, default: false) && w.routineId != nil
            ? TrainingMath.addingWarmups(w, exercises: exercisesById) : w
        if ready.routineId != nil { ready = WorkoutPrefs.applyRestByType(ready, exercises: exercisesById) }
        mutate { $0.activeWorkout = ready }
    }

    /// Esquece as contas guardadas (ex.: mudou o primeiro dia da semana).
    func clearMemo() { memoStore.removeAll() }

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

    func updateWorkout(_ w: Workout) {
        mutate { s in
            if let i = s.workouts.firstIndex(where: { $0.id == w.id }) { s.workouts[i] = w }
        }
    }

    func weeklyTotals(weeks: Int) -> [TrainingMath.WeekTotals] {
        memo("weekly\(weeks)", daily: true) { TrainingMath.weeklyTotals(state.workouts, weeks: weeks, today: DayKey.today) }
    }

    var weekStreak: Int { memo("streak", daily: true) { TrainingMath.weekStreak(state.workouts, today: DayKey.today) } }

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

    // MARK: - Whey de reserva

    /// Quanto falta de proteína no dia e a dose de whey sugerida (nil se ainda não é hora ou foi dispensado).
    func proteinTopUp(on day: String, now: Date = .now) -> (result: ProteinTopUp.Result, whey: Food?)? {
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let meals = entries(on: day).map(\.meal)
        guard ProteinTopUp.isDue(state.proteinTopUp, day: day, today: DayKey.from(now), nowMinutes: minutes, meals: meals) else { return nil }
        return proteinTopUpNow(on: day)
    }

    /// A conta sem olhar o horário (configurações e lembrete).
    func proteinTopUpNow(on day: String) -> (result: ProteinTopUp.Result, whey: Food?)? {
        guard let t = targets, let kcal = dayTargets(on: day)?.kcal else { return nil }
        let n = totals(on: day)
        let whey = ProteinTopUp.pickWhey(state.proteinTopUp, foods: foodsById, customIds: Set(state.customFoods.keys))
        let r = ProteinTopUp.suggest(eatenProtein: n[.protein] ?? 0, eatenKcal: n[.kcal] ?? 0, targetProtein: Double(t.protein),
                                     targetKcal: Double(kcal), whey: whey, minGap: state.proteinTopUp.minGapG)
        return (r, whey)
    }

    var wheyOptions: [Food] {
        ProteinTopUp.options(allFoods, customIds: Set(state.customFoods.keys))
    }

    func updateProteinTopUp(_ change: (inout ProteinTopUpSettings) -> Void) { mutate { change(&$0.proteinTopUp) } }

    /// Sódio do dia (total, sal, limite, fontes e alimentos sem o dado).
    func sodium(on day: String) -> Sodium.Day {
        Sodium.day(entries(on: day), foods: foodsById, limit: Sodium.limit(state.sodiumLimitMg))
    }

    func setSodiumLimit(_ mg: Int) { mutate { $0.sodiumLimitMg = Sodium.limit(mg) } }

    /// "Registrar dose": lança o whey na ceia com os gramas sugeridos.
    func logProteinTopUp(food: Food, grams: Double, label: String, on day: String) {
        addEntry(date: day, meal: ProteinTopUp.meal, foodId: food.id, grams: grams, note: label)
    }

    /// "Hoje não": esconde o aviso do dia.
    func dismissProteinTopUp(on day: String) { mutate { $0.proteinTopUp.dismiss(day) } }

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
            // % de gordura e medidas entram no histórico usado pelo check-in (sem sobrescrever o mesmo dia).
            let fatDays = Set(s.bodyFatLog.map(\.date))
            let sites: [String: BodyMeasurement.Site] = [
                "neck": .neck, "shoulder": .shoulders, "chest": .chest, "waist": .waist, "hips": .hips,
                "left_bicep": .leftBicep, "right_bicep": .rightBicep, "left_forearm": .leftForearm, "right_forearm": .rightForearm,
                "left_thigh": .leftThigh, "right_thigh": .rightThigh, "left_calf": .leftCalf, "right_calf": .rightCalf,
            ]
            let measureDays = Set(s.measurements.map(\.date))
            for m in r.measurements {
                if let pct = m.fatPercent, (3...60).contains(pct), !fatDays.contains(m.date) {
                    s.bodyFatLog.append(BodyFatReading(date: m.date, pct: pct))
                }
                var cm: [BodyMeasurement.Site: Double] = [:]
                for (k, v) in m.cm { if let site = sites[k], v > 0 { cm[site] = v } }
                if cm[.waist] == nil, let abdomen = m.cm["abdomen"], abdomen > 0 { cm[.waist] = abdomen }
                if !cm.isEmpty, !measureDays.contains(m.date) { s.measurements.append(BodyMeasurement(date: m.date, cm: cm)) }
            }
            s.bodyFatLog.sort { $0.date < $1.date }
            s.measurements.sort { $0.date < $1.date }
            // % de gordura mais recente vai para o perfil (fórmula Katch-McArdle do gasto).
            if let last = r.measurements.last(where: { $0.fatPercent != nil }), let pct = last.fatPercent, (3...60).contains(pct) {
                s.profile?.bodyFatPct = pct
                sum.bodyFat = pct
            }
        }
        applyLatestWeightToProfile()
        return sum
    }

    // MARK: - Importar do MacroFactor

    struct MacroFactorSummary {
        var days = 0
        var weights = 0
        var bodyFat = 0
        var measurements = 0
        var expenditureDays = 0
        var lastExpenditure: Int?
    }

    /// Junta a planilha do MacroFactor sem apagar nada daqui: pesagens, gordura e medidas só entram nos dias vazios;
    /// os totais diários só valem nos dias sem diário; o gasto do MacroFactor vira o ponto de partida do cálculo.
    func importMacroFactor(_ r: MacroFactorImport.Result) -> MacroFactorSummary {
        var sum = MacroFactorSummary()
        mutate { s in
            let diaryDays = Set(s.entries.map(\.date))
            for (d, n) in r.daily where !diaryDays.contains(d) {
                if s.importedIntake[d] == nil { sum.days += 1 }
                s.importedIntake[d] = n
            }
            let weightDays = Set(s.weights.map(\.date))
            for w in r.weights where !weightDays.contains(w.date) {
                s.weights.append(w)
                sum.weights += 1
            }
            let fatDays = Set(s.bodyFatLog.map(\.date))
            for f in r.bodyFat where !fatDays.contains(f.date) {
                s.bodyFatLog.append(f)
                sum.bodyFat += 1
            }
            s.bodyFatLog.sort { $0.date < $1.date }
            let measureDays = Set(s.measurements.map(\.date))
            for m in r.measurements where !measureDays.contains(m.date) {
                s.measurements.append(m)
                sum.measurements += 1
            }
            s.measurements.sort { $0.date < $1.date }
            for (d, v) in r.expenditure { s.importedExpenditure[d] = v }
            sum.expenditureDays = r.expenditure.count
            sum.lastExpenditure = r.expenditure.max { $0.key < $1.key }?.value
            if let bf = r.bodyFat.last?.pct { s.profile?.bodyFatPct = bf }
        }
        applyLatestWeightToProfile()
        return sum
    }

    struct MacroFactorFoodSummary {
        var entries = 0
        var days = 0
        var newFoods = 0
        var skippedDays = 0
    }

    /// Traz o registro de alimentos (CSV da exportação granular). Os alimentos entram em "Meus alimentos";
    /// dias em que você já registrou algo aqui ficam como estão; reimportar troca só o que veio do MacroFactor.
    func importMacroFactorFoods(_ log: MacroFactorImport.FoodLog) -> MacroFactorFoodSummary {
        var sum = MacroFactorFoodSummary()
        mutate { s in
            for f in log.foods {
                if s.customFoods[f.id] == nil { sum.newFoods += 1 }
                var food = f
                food.archived = s.customFoods[f.id]?.archived
                s.customFoods[f.id] = food
            }
            let ownDays = Set(s.entries.filter { !$0.id.hasPrefix("mf-") }.map(\.date))
            let byDay = Dictionary(grouping: log.entries, by: \.date)
            for (day, list) in byDay {
                if ownDays.contains(day) { sum.skippedDays += 1; continue }
                s.entries.removeAll { $0.date == day && $0.id.hasPrefix("mf-") }
                s.entries.append(contentsOf: list)
                sum.days += 1
                sum.entries += list.count
            }
        }
        return sum
    }

    /// Desfaz a importação dos totais, do gasto e dos alimentos registrados
    /// (pesagens, gordura e medidas ficam; alimentos usados em registros seus também).
    func clearMacroFactorImport() {
        mutate { s in
            s.importedIntake = [:]
            s.importedExpenditure = [:]
            s.entries.removeAll { $0.id.hasPrefix("mf-") }
            let used = Set(s.entries.map(\.foodId))
            for id in s.customFoods.keys where id.hasPrefix("mf-") && !used.contains(id) { s.customFoods[id] = nil }
        }
    }

    var macroFactorEntryCount: Int { state.entries.lazy.filter { $0.id.hasPrefix("mf-") }.count }

}

/// Prints automáticos no simulador (CI): `-HFShot diary|add|portion|meal|mealEditor` abre a tela com dados de exemplo.
enum ScreenshotMode {
    static var shot: String? { UserDefaults.standard.string(forKey: "HFShot") }
    static var isOn: Bool { shot != nil }

    static var tab: AppTab? {
        switch shot {
        case "diary": .diary
        case "add", "search", "portion", "meal", "mealEditor": .add
        default: nil
        }
    }

    static let yogurt = Food(id: "demo-yogurt", name: "Iogurte grego frutas vermelhas", brand: "Exemplo", source: .label,
                             category: "Laticínios", per100g: [.kcal: 156, .protein: 4.4, .carbs: 18.9, .sugars: 15, .addedSugars: 9, .fat: 6.7],
                             servingGrams: 90, servingDescription: "pote")

    static func comboMeal() -> SavedMeal {
        SavedMeal(id: "demo-combo", name: "Arroz, feijão e frango", items: [
            SavedMealItem(foodId: "taco-3", grams: 150, portion: "colher de servir", quantity: 3),
            SavedMealItem(foodId: "taco-561", grams: 140, portion: "concha", quantity: 1),
            SavedMealItem(foodId: "taco-410", grams: 120),
        ], meal: .lunch)
    }

    static func demoState() -> PersistedState {
        var s = PersistedState()
        s.profile = Profile(name: "Exemplo", sex: .male, heightCm: 178, weightKg: 71, bodyFatPct: 24, goal: .cut)
        s.customFoods[yogurt.id] = yogurt
        let today = DayKey.today
        func e(_ meal: Meal, _ id: String, _ g: Double, _ portion: String? = nil, _ q: Double? = nil) -> DiaryEntry {
            var x = DiaryEntry(date: today, meal: meal, foodId: id, grams: g)
            x.portion = portion
            x.quantity = q
            return x
        }
        s.entries = [
            e(.breakfast, "taco-53", 50, "unidade", 1),
            e(.breakfast, "taco-488", 100, "unidade", 2),
            e(.breakfast, "taco-458", 200, "copo", 1),
            e(.lunch, "taco-3", 150, "colher de servir", 3),
            e(.lunch, "taco-561", 140, "concha", 1),
            e(.lunch, "taco-410", 120),
            e(.snack, yogurt.id, 90, "pote", 1),
            e(.snack, "taco-182", 70, "unidade", 1),
        ]
        let combo = comboMeal()
        s.savedMeals[combo.id] = combo
        let bf = SavedMeal(id: "demo-bf", name: "Pão com ovo e leite", items: [
            SavedMealItem(foodId: "taco-53", grams: 50, portion: "unidade", quantity: 1),
            SavedMealItem(foodId: "taco-488", grams: 100, portion: "unidade", quantity: 2),
            SavedMealItem(foodId: "taco-458", grams: 200, portion: "copo", quantity: 1),
        ], meal: .breakfast)
        s.savedMeals[bf.id] = bf
        return s
    }

    @MainActor
    static func initialRoute(_ store: AppStore) -> AddRoute? {
        switch shot {
        case "portion": store.foodsById["taco-488"].map { AddRoute.portion($0) }
        case "meal": .savedMeal(comboMeal())
        case "mealEditor": .mealEditor(comboMeal())
        default: nil
        }
    }
}
