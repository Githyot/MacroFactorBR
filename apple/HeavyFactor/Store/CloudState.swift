import Foundation
import HeavyFactorCore

/// O que vai para a nuvem (conector do Claude) e como juntar o que o Claude gravou lá.
extension PersistedState {
    /// Campos que só fazem sentido neste aparelho e nunca saem dele.
    static let localOnlyKeys: Set<String> = [
        "healthSync", "lastHealthSync", "workoutsToHealth", "activeWorkout", "appMode",
        "backupBookmark", "backupFolderName", "autoBackup", "lastBackupAt", "cloud",
    ]

    private static let payloadEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    /// JSON sem os campos locais. Com `updatedAt`, é o documento enviado ao servidor.
    /// `keeping`: campos do servidor que o app não leu; vão como estavam lá, por cima dos daqui.
    func cloudPayload(updatedAt: Date? = nil, keeping: Data? = nil) throws -> Data {
        let raw = try Self.payloadEncoder.encode(self)
        guard var obj = try JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return raw }
        for k in Self.localOnlyKeys { obj[k] = nil }
        // Avisa o conector que este app lê os micronutrientes novos (fósforo, B1…, ômegas).
        obj["nutrientFormat"] = 2
        if let keeping, let kept = try? JSONSerialization.jsonObject(with: keeping) as? [String: Any] {
            for (k, v) in kept where !Self.localOnlyKeys.contains(k) { obj[k] = v }
        }
        if let updatedAt { obj["updatedAt"] = ISO8601DateFormatter().string(from: updatedAt) }
        return try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
    }

    /// Lê a linha do servidor sem quebrar num campo estranho (os ilegíveis vêm em `failed`).
    static func decodeRemote(_ data: Data) throws -> (state: PersistedState, failed: Set<String>) {
        let box = DecodeFailures()
        let d = JSONDecoder()
        d.dateDecodingStrategy = FlexibleDate.strategy
        d.userInfo[.decodeFailures] = box
        let s = try d.decode(PersistedState.self, from: data)
        return (s, box.keys)
    }

    /// Mescla de três vias: `base` é o último envio. Campos locais ficam sempre como estão aqui.
    static func merged(base: PersistedState?, local: PersistedState, remote: PersistedState, failed: Set<String>) -> PersistedState {
        var out = local
        let has = base != nil
        func ok(_ key: String) -> Bool { !failed.contains(key) }

        if ok("profile"), let r = remote.profile {
            out.profile = local.profile.map { CloudMerge.value(base: base?.profile, hasBase: has, local: $0, remote: r) } ?? r
        }
        if ok("customFoods") { out.customFoods = CloudMerge.keyed(base: base?.customFoods, local: local.customFoods, remote: remote.customFoods) }
        if ok("entries") { out.entries = CloudMerge.list(base: base?.entries, local: local.entries, remote: remote.entries) { $0.id } }
        if ok("weights") {
            out.weights = CloudMerge.list(base: base?.weights, local: local.weights, remote: remote.weights) { $0.date }
                .sorted { $0.date < $1.date }
        }
        if ok("favorites") {
            out.favorites = CloudMerge.set(base: base.map { Set($0.favorites) }, local: Set(local.favorites), remote: Set(remote.favorites)).sorted()
        }
        if ok("stepsLog") { out.stepsLog = CloudMerge.keyed(base: base?.stepsLog, local: local.stepsLog, remote: remote.stepsLog) }
        if ok("waterLog") { out.waterLog = CloudMerge.keyed(base: base?.waterLog, local: local.waterLog, remote: remote.waterLog) }
        if ok("savedMeals") { out.savedMeals = CloudMerge.keyed(base: base?.savedMeals, local: local.savedMeals, remote: remote.savedMeals) }
        if ok("trainingDays") { out.trainingDays = CloudMerge.set(base: base?.trainingDays, local: local.trainingDays, remote: remote.trainingDays) }
        if ok("autoWeightFromLog") {
            out.autoWeightFromLog = CloudMerge.value(base: base?.autoWeightFromLog, hasBase: has, local: local.autoWeightFromLog, remote: remote.autoWeightFromLog)
        }
        if ok("workouts") {
            out.workouts = CloudMerge.list(base: base?.workouts, local: local.workouts, remote: remote.workouts) { $0.id }
                .sorted { $0.startedAt > $1.startedAt }
        }
        if ok("routines") { out.routines = CloudMerge.keyed(base: base?.routines, local: local.routines, remote: remote.routines) }
        if ok("customExercises") { out.customExercises = CloudMerge.keyed(base: base?.customExercises, local: local.customExercises, remote: remote.customExercises) }
        if ok("supplements") { out.supplements = CloudMerge.keyed(base: base?.supplements, local: local.supplements, remote: remote.supplements) }
        if ok("supplementLog") { out.supplementLog = CloudMerge.keyed(base: base?.supplementLog, local: local.supplementLog, remote: remote.supplementLog) }
        if ok("checkIns") { out.checkIns = CloudMerge.list(base: base?.checkIns, local: local.checkIns, remote: remote.checkIns) { $0.id } }
        if ok("bodyFatLog") {
            out.bodyFatLog = CloudMerge.list(base: base?.bodyFatLog, local: local.bodyFatLog, remote: remote.bodyFatLog) { $0.id }
                .sorted { $0.date < $1.date }
        }
        if ok("measurements") { out.measurements = CloudMerge.list(base: base?.measurements, local: local.measurements, remote: remote.measurements) { $0.id } }
        if ok("goalHistory") { out.goalHistory = CloudMerge.list(base: base?.goalHistory, local: local.goalHistory, remote: remote.goalHistory) { $0.id } }
        if ok("expenditureDynamic") {
            out.expenditureDynamic = CloudMerge.value(base: base?.expenditureDynamic, hasBase: has, local: local.expenditureDynamic, remote: remote.expenditureDynamic)
        }
        if ok("importedIntake") { out.importedIntake = CloudMerge.keyed(base: base?.importedIntake, local: local.importedIntake, remote: remote.importedIntake) }
        if ok("importedExpenditure") {
            out.importedExpenditure = CloudMerge.keyed(base: base?.importedExpenditure, local: local.importedExpenditure, remote: remote.importedExpenditure)
        }
        if ok("shoppingList") {
            out.shoppingList = Shopping.merged(base: base?.shoppingList, hasBase: has, local: local.shoppingList, remote: remote.shoppingList)
        }
        if ok("cookingFactors") {
            out.cookingFactors = CloudMerge.keyed(base: base?.cookingFactors, local: local.cookingFactors, remote: remote.cookingFactors)
        }
        if ok("proteinTopUp") {
            out.proteinTopUp = CloudMerge.value(base: base?.proteinTopUp, hasBase: has, local: local.proteinTopUp, remote: remote.proteinTopUp)
        }
        if ok("sodiumLimitMg") {
            out.sodiumLimitMg = CloudMerge.value(base: base?.sodiumLimitMg, hasBase: has, local: local.sodiumLimitMg, remote: remote.sodiumLimitMg)
        }
        if ok("shoppingHistory") {
            out.shoppingHistory = CloudMerge.list(base: base?.shoppingHistory, local: local.shoppingHistory, remote: remote.shoppingHistory) { $0.id }
                .sorted { $0.startDate < $1.startDate }
        }
        return out
    }
}

extension AppStore {
    /// Aplica o resultado da mescla com a nuvem (mantém os campos locais deste aparelho).
    func applyCloudMerge(_ merged: PersistedState) {
        update { s in
            let cloud = s.cloud
            var m = merged
            m.healthSync = s.healthSync
            m.lastHealthSync = s.lastHealthSync
            m.workoutsToHealth = s.workoutsToHealth
            m.activeWorkout = s.activeWorkout
            m.appMode = s.appMode
            m.backupBookmark = s.backupBookmark
            m.backupFolderName = s.backupFolderName
            m.autoBackup = s.autoBackup
            m.lastBackupAt = s.lastBackupAt
            m.cloud = cloud
            s = m
        }
    }

    func updateCloud(_ change: (inout CloudSettings) -> Void) { update { change(&$0.cloud) } }
}
