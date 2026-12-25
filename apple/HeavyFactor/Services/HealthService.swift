import Foundation
import HealthKit
import HeavyFactorCore
import Observation

/// Conexão com o Apple Saúde: lê e grava o peso, lê altura, % de gordura, sexo e data de nascimento,
/// e avisa o app quando uma nova pesagem chega (balança inteligente, outro app ou o próprio Saúde).
@MainActor
@Observable
final class HealthService {
    private let store = HKHealthStore()
    private var observer: HKObserverQuery?

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }
    var isSyncing = false
    var lastError: String?
    var stepsToday: Int?

    private let bodyMass = HKQuantityType(.bodyMass)
    private let height = HKQuantityType(.height)
    private let bodyFat = HKQuantityType(.bodyFatPercentage)
    private let steps = HKQuantityType(.stepCount)

    private var readTypes: Set<HKObjectType> {
        [bodyMass, height, bodyFat, steps,
         HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)]
    }

    private let activeEnergy = HKQuantityType(.activeEnergyBurned)

    private var shareTypes: Set<HKSampleType> { [bodyMass, HKObjectType.workoutType(), activeEnergy] }

    /// Mostra a folha de permissão do Saúde (só aparece uma vez; depois o usuário muda em Ajustes › Saúde).
    func requestAuthorization() async -> Bool {
        guard isAvailable else {
            lastError = "O Apple Saúde não está disponível neste aparelho."
            return false
        }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            lastError = nil
            return true
        } catch {
            lastError = Self.explain(error)
            return false
        }
    }

    /// Mensagem de erro com a causa provável quando o app foi reinstalado por fora da App Store.
    static func explain(_ error: Error) -> String {
        let base = error.localizedDescription
        switch provisioningHasHealthKit {
        case false?:
            return "O Apple Saúde recusou o acesso: o perfil de assinatura que instalou o app (AltStore) não inclui a permissão do Saúde. Use a ponte pelo Atalhos (Perfil › Integrações)."
        case true?:
            return "O Apple Saúde recusou o acesso, embora a assinatura inclua o Saúde. Erro: \(base)"
        case nil where base.contains("entitlement"):
            return "O iPhone não liberou o Apple Saúde para esta instalação (AltStore). Use a ponte pelo Atalhos (Perfil › Integrações)."
        case nil:
            return "O Apple Saúde recusou o acesso. Erro: \(base)"
        }
    }

    /// Lê o perfil de assinatura embutido no app (o AltStore cria um ao instalar) e diz se ele libera o HealthKit.
    /// nil quando não há perfil (App Store, TestFlight, simulador).
    static var provisioningHasHealthKit: Bool? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"), let end = text.range(of: "</plist>"),
              start.lowerBound < end.upperBound,
              let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let ents = plist["Entitlements"] as? [String: Any]
        else { return nil }
        return (ents["com.apple.developer.healthkit"] as? Bool) == true
    }

    var canWriteWeight: Bool { store.authorizationStatus(for: bodyMass) == .sharingAuthorized }

    // MARK: - Peso

    /// Pesagens dos últimos `days` dias, uma por dia (a última do dia vale).
    func readWeights(days: Int = 365) async throws -> [WeightEntry] {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: bodyMass, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let samples = try await descriptor.result(for: store)
        var byDay: [String: WeightEntry] = [:]
        for s in samples {
            let kg = s.quantity.doubleValue(for: .gramUnit(with: .kilo))
            let day = DayKey.from(s.startDate)
            byDay[day] = WeightEntry(date: day, kg: (kg * 10).rounded() / 10, source: .health)
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    /// Grava a pesagem feita no app, substituindo a que o app gravou no mesmo dia.
    func saveWeight(_ kg: Double, on day: String) async throws {
        try await deleteOwnWeights(on: day)
        var date = DayKey.date(day)
        if day == DayKey.today { date = .now }
        let sample = HKQuantitySample(
            type: bodyMass,
            quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
            start: date, end: date,
            metadata: [HKMetadataKeyWasUserEntered: true]
        )
        try await store.save(sample)
    }

    /// Apaga só as pesagens que o próprio app gravou naquele dia (nunca as da balança ou de outros apps).
    func deleteOwnWeights(on day: String) async throws {
        let start = Calendar.current.startOfDay(for: DayKey.date(day))
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end),
            HKQuery.predicateForObjects(from: HKSource.default()),
        ])
        _ = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Int, Error>) in
            store.deleteObjects(of: bodyMass, predicate: predicate) { _, count, error in
                if let error { cont.resume(throwing: error) } else { cont.resume(returning: count) }
            }
        }
    }

    /// Medições de % de gordura (balança de bioimpedância etc.), uma por dia.
    func readBodyFat(days: Int = 365) async throws -> [BodyFatReading] {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: bodyFat, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        var byDay: [String: BodyFatReading] = [:]
        for s in try await descriptor.result(for: store) {
            let pct = (s.quantity.doubleValue(for: .percent()) * 1000).rounded() / 10
            let day = DayKey.from(s.startDate)
            byDay[day] = BodyFatReading(date: day, pct: pct, source: .health)
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    /// Passos por dia (para a planilha exportada).
    func readSteps(days: Int = 730) async -> [String: Int] {
        guard isAvailable else { return [:] }
        let start = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: steps, predicate: predicate),
            options: .cumulativeSum,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var out: [String: Int] = [:]
        collection.enumerateStatistics(from: start, to: .now) { stats, _ in
            if let sum = stats.sumQuantity() {
                let n = Int(sum.doubleValue(for: .count()))
                if n > 0 { out[DayKey.from(stats.startDate)] = n }
            }
        }
        return out
    }

    // MARK: - Treinos

    /// Ids dos treinos que o app já mandou ao Saúde (só neste aparelho). Um treino mandado não volta
    /// a ser mandado, mesmo que a pessoa o apague no Saúde.
    private static let sentKey = "health.sentWorkouts"
    private var sentWorkouts: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.sentKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.sentKey) }
    }
    var isSendingWorkouts = false
    /// Resultado do último envio, para a tela de Perfil.
    var workoutsStatus: String?
    /// Por que o último envio de treinos falhou (nil quando deu certo).
    var workoutsError: String?

    private var canWriteWorkouts: Bool {
        store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    /// Pede a permissão de gravar treinos se ela ainda não foi pedida. Falso se a pessoa negou.
    private func ensureWorkoutPermission() async -> Bool {
        guard isAvailable else { return false }
        if store.authorizationStatus(for: HKObjectType.workoutType()) == .notDetermined {
            _ = await requestAuthorization()
        }
        return canWriteWorkouts
    }

    /// Grava um treino de musculação no Saúde, como o Hevy: aparece no app Fitness com o nome da rotina
    /// (ex.: "B1"), a duração e as calorias, e conta no anel de Movimento.
    func saveWorkout(_ w: Workout, kcal: Int) async throws {
        guard let end = w.endDate else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        try await builder.beginCollection(at: w.startDate)
        if kcal > 0, store.authorizationStatus(for: activeEnergy) == .sharingAuthorized {
            let sample = HKQuantitySample(type: activeEnergy,
                                          quantity: HKQuantity(unit: .kilocalorie(), doubleValue: Double(kcal)),
                                          start: w.startDate, end: end)
            try await builder.addSamples([sample])
        }
        var meta: [String: Any] = [HKMetadataKeyIndoorWorkout: true, HKMetadataKeyExternalUUID: w.id]
        let name = w.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // O Fitness usa este campo como título do treino de apps de terceiros (é assim que o "B1" do Hevy aparece).
        if !name.isEmpty { meta[HKMetadataKeyWorkoutBrandName] = name }
        try await builder.addMetadata(meta)
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
        sentWorkouts.insert(w.id)
    }

    /// Treinos que este app gravou no Saúde desde `start`: ids (dos gravados com id) e inícios.
    private func ownWorkouts(since start: Date?) async throws -> (ids: Set<String>, starts: [Date]) {
        var preds = [HKQuery.predicateForObjects(from: HKSource.default())]
        if let start { preds.append(HKQuery.predicateForSamples(withStart: start, end: nil)) }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(NSCompoundPredicate(andPredicateWithSubpredicates: preds))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let found = try await descriptor.result(for: store)
        return (Set(found.compactMap { $0.metadata?[HKMetadataKeyExternalUUID] as? String }), found.map(\.startDate))
    }

    private func kcal(for w: Workout, app: AppStore) -> Int {
        TrainingMath.estimateKcal(durationMin: w.durationMin(), bodyWeightKg: app.profile?.weightKg ?? 75)
    }

    /// Manda ao Saúde os treinos do app que ainda não estão lá: o que acabou de terminar, os que vieram do
    /// Claude ou de outro aparelho e os que falharam antes. `days`: só os dos últimos dias (nil = todos).
    /// Os importados do Hevy ficam de fora (o Hevy já os mandou). Devolve quantos foram gravados.
    @discardableResult
    func sendWorkouts(from app: AppStore, days: Int? = 30, askPermission: Bool = true) async -> Int {
        guard isAvailable, app.state.healthSync, app.state.workoutsToHealth, !isSendingWorkouts else { return 0 }
        if askPermission {
            guard await ensureWorkoutPermission() else {
                workoutsError = "O Saúde não deu permissão para gravar treinos. Libere em Ajustes › Saúde › Acesso a Dados e Dispositivos › HeavyFactor."
                return 0
            }
        } else if !canWriteWorkouts { return 0 }
        isSendingWorkouts = true
        defer { isSendingWorkouts = false }
        let since = days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) }
        do {
            let existing = try await ownWorkouts(since: since.map { $0.addingTimeInterval(-86_400) })
            let todo = HealthWorkouts.pending(app.state.workouts, sent: sentWorkouts, inHealthIds: existing.ids,
                                              inHealthStarts: existing.starts, since: since)
            workoutsError = nil
            var saved = 0
            for w in todo {
                try await saveWorkout(w, kcal: kcal(for: w, app: app))
                saved += 1
            }
            if saved > 0 || days == nil {
                workoutsStatus = saved == 0 ? "Nenhum treino novo para enviar."
                    : saved == 1 ? "1 treino enviado ao Apple Saúde." : "\(saved) treinos enviados ao Apple Saúde."
            }
            return saved
        } catch {
            workoutsError = Self.explain(error)
            return 0
        }
    }

    /// Apaga do Saúde o treino que este app gravou com aquele id (nunca treinos de outros apps).
    func deleteWorkout(id: String) async {
        guard isAvailable, canWriteWorkouts else { return }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [id]),
        ])
        _ = try? await withCheckedThrowingContinuation { (cont: CheckedContinuation<Int, Error>) in
            store.deleteObjects(of: HKObjectType.workoutType(), predicate: predicate) { _, count, error in
                if let error { cont.resume(throwing: error) } else { cont.resume(returning: count) }
            }
        }
    }

    /// Treino editado no app: troca o que está no Saúde (nome, horário, duração, calorias).
    func replaceWorkout(_ w: Workout, app: AppStore) async {
        guard sentWorkouts.contains(w.id), isAvailable, canWriteWorkouts else { return }
        await deleteWorkout(id: w.id)
        do { try await saveWorkout(w, kcal: kcal(for: w, app: app)) } catch {
            workoutsError = Self.explain(error)
        }
    }

    // MARK: - Perfil

    struct BodyInfo {
        var birthDate: Date?
        var sex: Sex?
        var heightCm: Double?
        var weightKg: Double?
        var bodyFatPct: Double?
    }

    /// Dados para preencher o perfil automaticamente.
    func readBodyInfo() async -> BodyInfo {
        var info = BodyInfo()
        if let dob = try? store.dateOfBirthComponents(), let d = Calendar.current.date(from: dob) { info.birthDate = d }
        if let sex = try? store.biologicalSex().biologicalSex {
            info.sex = sex == .male ? .male : sex == .female ? .female : nil
        }
        if let h = await latest(height) { info.heightCm = (h.doubleValue(for: .meterUnit(with: .centi)) * 10).rounded() / 10 }
        if let w = await latest(bodyMass) { info.weightKg = (w.doubleValue(for: .gramUnit(with: .kilo)) * 10).rounded() / 10 }
        if let f = await latest(bodyFat) { info.bodyFatPct = (f.doubleValue(for: .percent()) * 1000).rounded() / 10 }
        return info
    }

    private func latest(_ type: HKQuantityType) async -> HKQuantity? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )
        return try? await descriptor.result(for: store).first?.quantity
    }

    func readStepsToday() async {
        let start = Calendar.current.startOfDay(for: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: steps, predicate: predicate),
            options: .cumulativeSum
        )
        if let sum = try? await descriptor.result(for: store)?.sumQuantity() {
            stepsToday = Int(sum.doubleValue(for: .count()))
        }
    }

    // MARK: - Sincronização

    /// Lê as pesagens do Saúde, junta com as do app e recalcula as metas.
    func sync(into app: AppStore) async {
        guard isAvailable, app.state.healthSync, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        // Pede de novo as permissões: tipos novos (passos, por exemplo) só aparecem para quem ligou o Saúde
        // depois que eles entraram no app. Sem nada novo, o iOS não mostra nada.
        try? await store.requestAuthorization(toShare: shareTypes, read: readTypes)
        do {
            let weights = try await readWeights()
            app.mergeHealthWeights(weights)
            if let fat = try? await readBodyFat() { app.mergeHealthBodyFat(fat) }
            app.markHealthSynced()
            await readStepsToday()
            // Passos do Saúde vão para o stepsLog sincronizado (o conector do Claude lê de lá).
            let firstTime = app.state.stepsLog.isEmpty
            app.mergeHealthSteps(await readSteps(days: firstTime ? 365 : 45))
            lastError = nil
            // Treinos do app que ainda não estão no Saúde (vindos do Claude, de outro aparelho ou que falharam).
            await sendWorkouts(from: app, askPermission: false)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Fica de olho em novas pesagens, inclusive com o app em segundo plano.
    func startObserving(_ app: AppStore) {
        guard isAvailable, observer == nil, app.state.healthSync else { return }
        let query = HKObserverQuery(sampleType: bodyMass, predicate: nil) { [weak self] _, completion, _ in
            Task { @MainActor in
                await self?.sync(into: app)
                completion()
            }
        }
        observer = query
        store.execute(query)
        store.enableBackgroundDelivery(for: bodyMass, frequency: .immediate) { _, _ in }
    }

    func stopObserving() {
        if let observer { store.stop(observer) }
        observer = nil
        store.disableBackgroundDelivery(for: bodyMass) { _, _ in }
    }
}
