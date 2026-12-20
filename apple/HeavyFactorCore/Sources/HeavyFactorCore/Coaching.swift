import Foundation

// Coach adaptativo no estilo MacroFactor:
// 1. o gasto diário (TDEE) é reestimado todo dia a partir do que foi comido e da tendência do peso;
// 2. uma vez por semana o check-in revisa peso de tendência e % de gordura, recalcula a meta de calorias
//    pelo ritmo desejado e rebalanceia os macros (proteína primeiro, depois gordura, o resto em carboidrato);
// 3. entre um check-in e outro as metas ficam fixas, para a semana ser previsível.
// O ritmo de atualização do gasto foi calibrado com uma exportação real do MacroFactor (diferença < 15 kcal),
// e a meta de calorias e os macros batem com o programa que o MacroFactor deu para os mesmos dados.

// MARK: - Programa de macros

public enum MacroProgram: String, Codable, CaseIterable, Sendable {
    case balanced, lowFat, lowCarb

    public var label: String {
        switch self {
        case .balanced: "Equilibrado"
        case .lowFat: "Pouca gordura"
        case .lowCarb: "Pouco carboidrato"
        }
    }

    public var description: String {
        switch self {
        case .balanced: "Gordura em 30% das calorias, o resto em carboidrato"
        case .lowFat: "Gordura em 20% das calorias, mais carboidrato para o treino"
        case .lowCarb: "Carboidrato até 30% das calorias, o resto em gordura"
        }
    }

    /// Parte das calorias que vai para gordura (no pouco carboidrato é o mínimo).
    var fatShare: Double {
        switch self {
        case .balanced: 0.30
        case .lowFat: 0.20
        case .lowCarb: 0.40
        }
    }
}

// MARK: - Datas sem fuso (dia civil)

enum CivilDay {
    /// Número do dia desde 1970-01-01 para uma chave AAAA-MM-DD (algoritmo de Howard Hinnant).
    static func number(_ key: String) -> Int {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return 0 }
        let y = p[1] <= 2 ? p[0] - 1 : p[0]
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (p[1] + 9) % 12
        let doy = (153 * mp + 2) / 5 + p[2] - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    static func key(_ n: Int) -> String {
        let z = n + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        let y = yoe + era * 400 + (m <= 2 ? 1 : 0)
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// 1 = domingo … 7 = sábado (como o Calendar do iOS).
    static func weekday(_ key: String) -> Int {
        // 1970-01-01 foi quinta-feira (5).
        ((number(key) % 7 + 7 + 4) % 7) + 1
    }
}

// MARK: - Composição corporal

/// Medição de % de gordura (balança de bioimpedância, Apple Saúde, adipômetro ou avaliação visual).
public struct BodyFatReading: Codable, Hashable, Identifiable, Sendable {
    public enum Source: String, Codable, Sendable { case app, health }
    public var date: String
    public var pct: Double
    public var source: Source
    public var id: String { date }

    public init(date: String, pct: Double, source: Source = .app) {
        self.date = date
        self.pct = pct
        self.source = source
    }
}

/// Medidas corporais em cm (as mesmas da planilha do MacroFactor).
public struct BodyMeasurement: Codable, Hashable, Identifiable, Sendable {
    public enum Site: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
        case neck, shoulders, chest, waist, hips, leftBicep, rightBicep, leftForearm, rightForearm,
             leftThigh, rightThigh, leftCalf, rightCalf

        public var label: String {
            switch self {
            case .neck: "Pescoço"
            case .shoulders: "Ombros"
            case .chest: "Peito"
            case .waist: "Cintura"
            case .hips: "Quadril"
            case .leftBicep: "Braço esquerdo"
            case .rightBicep: "Braço direito"
            case .leftForearm: "Antebraço esquerdo"
            case .rightForearm: "Antebraço direito"
            case .leftThigh: "Coxa esquerda"
            case .rightThigh: "Coxa direita"
            case .leftCalf: "Panturrilha esquerda"
            case .rightCalf: "Panturrilha direita"
            }
        }
    }

    public var date: String
    public var cm: [Site: Double]
    public var id: String { date }

    public init(date: String, cm: [Site: Double] = [:]) {
        self.date = date
        self.cm = cm
    }
}

public enum BodyComposition {
    /// Energia guardada por kg de gordura e de massa magra (Hall, 2008).
    public static let fatKcalPerKg = 9440.0
    public static let leanKcalPerKg = 1816.0

    /// % de gordura típica quando a pessoa não mediu (só para a densidade de energia, nunca exibida como medida).
    public static func typicalBodyFatPct(_ sex: Sex) -> Double { sex == .male ? 18 : 28 }

    /// Fração de gordura numa mudança de peso, pela equação de Forbes: quem tem mais gordura perde (e ganha) mais gordura.
    public static func fatShareOfChange(fatMassKg: Double) -> Double {
        let f = max(fatMassKg, 1)
        return min(max(f / (f + 10.4), 0.2), 0.95)
    }

    /// kcal por kg de peso ganho ou perdido para essa composição corporal.
    public static func energyDensity(weightKg: Double, bodyFatPct: Double) -> Double {
        let share = fatShareOfChange(fatMassKg: weightKg * bodyFatPct / 100)
        return share * fatKcalPerKg + (1 - share) * leanKcalPerKg
    }

    /// Projeta a % de gordura depois de uma mudança de peso, sem nova medição.
    public static func project(bodyFatPct: Double, fromWeightKg: Double, toWeightKg: Double) -> Double {
        guard fromWeightKg > 0, toWeightKg > 0 else { return bodyFatPct }
        let fat = fromWeightKg * bodyFatPct / 100
        let delta = toWeightKg - fromWeightKg
        let newFat = max(0.5, fat + delta * fatShareOfChange(fatMassKg: fat))
        return min(max(newFat / toWeightKg * 100, 3), 60)
    }

    /// Mediana das medições recentes: bioimpedância oscila muito de um dia para o outro.
    public static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}

// MARK: - Gasto diário adaptativo

public struct ExpenditurePoint: Codable, Hashable, Sendable {
    public var date: String
    public var kcal: Int
    /// false quando o dia não teve dados para atualizar (o valor fica congelado).
    public var updated: Bool

    public init(date: String, kcal: Int, updated: Bool) {
        self.date = date
        self.kcal = kcal
        self.updated = updated
    }
}

public struct ExpenditureEstimate: Equatable, Sendable {
    /// Gasto atual (último dia da série).
    public var tdee: Int
    /// Ponto de partida pela fórmula.
    public var formulaTdee: Int
    /// Um valor por dia, do primeiro dado até hoje.
    public var series: [ExpenditurePoint]
    /// Dias com diário completo e pesagens nas últimas 3 semanas.
    public var loggedDays: Int
    public var weighIns: Int
    public var avgIntake: Int?
    /// Variação semanal do peso de tendência nas últimas 3 semanas.
    public var weeklyChangeKg: Double
    /// Quantos dias o gasto já foi corrigido pelos seus dados.
    public var updatedDays: Int
    /// Dias com diário completo nos últimos 7 dias.
    public var loggedWeek: Int = 0

    public init(tdee: Int, formulaTdee: Int, series: [ExpenditurePoint], loggedDays: Int, weighIns: Int, avgIntake: Int?,
                weeklyChangeKg: Double, updatedDays: Int, loggedWeek: Int = 0) {
        self.tdee = tdee
        self.formulaTdee = formulaTdee
        self.series = series
        self.loggedDays = loggedDays
        self.weighIns = weighIns
        self.avgIntake = avgIntake
        self.weeklyChangeKg = weeklyChangeKg
        self.updatedDays = updatedDays
        self.loggedWeek = loggedWeek
    }

    /// Já saiu da fórmula.
    public var isAdaptive: Bool { updatedDays > 0 }

    /// O que falta para o gasto começar a se ajustar (vazio = nada).
    public var missingToStart: [String] {
        var out: [String] = []
        let d = Expenditure.minLoggedInWindow - loggedDays
        if d > 0 { out.append("\(d) \(d == 1 ? "dia" : "dias") de diário completo nas últimas 3 semanas") }
        let w = Expenditure.minLoggedInWeek - loggedWeek
        if w > 0 { out.append("\(w) \(w == 1 ? "dia" : "dias") de diário completo nesta semana") }
        let p = Expenditure.minWeighIns - weighIns
        if p > 0 { out.append("\(p) \(p == 1 ? "pesagem" : "pesagens")") }
        return out
    }
    /// Depois de ~2 semanas de atualizações o valor já está bem calibrado.
    public var isCalibrated: Bool { updatedDays >= 14 }
}

public enum Expenditure {
    /// Janela usada para comparar comida e peso.
    public static let windowDays = 21
    /// Quanto da diferença entre o observado e o estimado entra por dia (calibrado com dados do MacroFactor).
    public static let dailyGain = 0.04
    /// Limite de mudança por dia, para um dado estranho não derrubar o valor.
    public static let maxDailyStep = 15.0
    public static let minLoggedInWindow = 7
    public static let minLoggedInWeek = 4
    public static let minWeighIns = 3
    /// Abaixo disso o dia provavelmente ficou incompleto no diário.
    public static let minDayKcal = 800.0

    /// Peso de tendência por dia; dias sem pesagem repetem a tendência.
    public static func dailyTrend(_ weights: [WeightEntry], from start: Int, to end: Int) -> [Int: Double] {
        // Mesma tendência da tela (média móvel no tempo, que recomeça depois de um intervalo longo).
        let byDay = Dictionary(WeightMath.trend(weights).map { (CivilDay.number($0.date), $0.kg) }, uniquingKeysWith: { _, b in b })
        let first = byDay.keys.min() ?? start
        var out: [Int: Double] = [:]
        var t: Double?
        guard first <= end else { return out }
        for d in first...end {
            if let kg = byDay[d] { t = kg }
            if d >= start, let t { out[d] = t }
        }
        return out
    }

    private static func slope(_ pts: [(Double, Double)]) -> Double {
        guard pts.count >= 2 else { return 0 }
        let n = Double(pts.count)
        let mx = pts.reduce(0) { $0 + $1.0 } / n
        let my = pts.reduce(0) { $0 + $1.1 } / n
        var num = 0.0, den = 0.0
        for p in pts {
            num += (p.0 - mx) * (p.1 - my)
            den += (p.0 - mx) * (p.0 - mx)
        }
        return den == 0 ? 0 : num / den
    }

    /// Estima o gasto dia a dia.
    /// - Parameters:
    ///   - startTdee: gasto inicial (fórmula); a série começa nele e anda aos poucos na direção do observado.
    ///   - seed: gasto já calculado por outro app (MacroFactor importado); nesses dias vale o valor dele e o cálculo segue dali.
    public static func estimate(weights: [WeightEntry], intakeByDate: [String: Double], today: String,
                                startTdee: Double, seed: [String: Int] = [:]) -> ExpenditureEstimate {
        let end = CivilDay.number(today)
        let dataDays = weights.map { CivilDay.number($0.date) } + intakeByDate.keys.map(CivilDay.number) + seed.keys.map(CivilDay.number)
        // Até 2 anos de histórico para não pesar no aparelho.
        let start = max(min(dataDays.min() ?? end, end), end - 730)
        let trend = dailyTrend(weights, from: start - windowDays, to: end)
        let intake = Dictionary(intakeByDate.compactMap { k, v in v >= minDayKcal ? (CivilDay.number(k), v) : nil },
                                uniquingKeysWith: { a, _ in a })
        let weighDays = Set(weights.map { CivilDay.number($0.date) })
        let density = TargetsMath.kcalPerKg

        var e = startTdee
        var series: [ExpenditurePoint] = []
        var updatedDays = 0
        for d in start...end {
            let window = (d - windowDays + 1)...d
            let logged = window.filter { intake[$0] != nil }
            let loggedWeek = ((d - 6)...d).filter { intake[$0] != nil }.count
            let weighIns = window.filter { weighDays.contains($0) }.count
            var updated = false
            if let seeded = seed[CivilDay.key(d)] {
                e = Double(seeded)
                updated = true
                updatedDays += 1
            } else if logged.count >= minLoggedInWindow, loggedWeek >= minLoggedInWeek, weighIns >= minWeighIns {
                let pts = window.compactMap { day in trend[day].map { (Double(day), $0) } }
                let avg = logged.reduce(0.0) { $0 + intake[$1]! } / Double(logged.count)
                let observed = avg - slope(pts) * density
                let step = min(max(dailyGain * (observed - e), -maxDailyStep), maxDailyStep)
                e += step
                updated = true
                updatedDays += 1
            }
            series.append(ExpenditurePoint(date: CivilDay.key(d), kcal: Int(e.rounded()), updated: updated))
        }

        let window = (end - windowDays + 1)...end
        let logged = window.filter { intake[$0] != nil }
        let pts = window.compactMap { day in trend[day].map { (Double(day), $0) } }
        return ExpenditureEstimate(
            tdee: Int(e.rounded()),
            formulaTdee: Int(startTdee.rounded()),
            series: series,
            loggedDays: logged.count,
            weighIns: window.filter { weighDays.contains($0) }.count,
            avgIntake: logged.isEmpty ? nil : Int((logged.reduce(0.0) { $0 + intake[$1]! } / Double(logged.count)).rounded()),
            weeklyChangeKg: slope(pts) * 7,
            updatedDays: updatedDays,
            loggedWeek: ((end - 6)...end).filter { intake[$0] != nil }.count
        )
    }
}

// MARK: - Histórico de metas

/// Um período com o mesmo objetivo (o "Goal History" do MacroFactor).
public struct GoalPeriod: Codable, Hashable, Identifiable, Sendable {
    public var start: String
    public var goal: Goal
    public var startWeightKg: Double
    public var goalWeightKg: Double?
    /// % do peso por semana, com sinal.
    public var weeklyRatePct: Double
    public var id: String { start }

    public init(start: String, goal: Goal, startWeightKg: Double, goalWeightKg: Double?, weeklyRatePct: Double) {
        self.start = start
        self.goal = goal
        self.startWeightKg = startWeightKg
        self.goalWeightKg = goalWeightKg
        self.weeklyRatePct = weeklyRatePct
    }
}

// MARK: - Check-in semanal

public struct CheckIn: Codable, Hashable, Identifiable, Sendable {
    public enum BodyFatSource: String, Codable, Sendable { case measured, projected, profile, unknown }

    public var date: String
    public var trendWeightKg: Double
    public var weeklyChangeKg: Double
    public var bodyFatPct: Double?
    public var bodyFatSource: BodyFatSource
    public var tdee: Int
    public var calibrated: Bool
    public var avgIntake: Int?
    public var loggedDays: Int
    public var goal: Goal
    /// Ritmo usado, em % do peso por semana, com sinal (negativo na definição).
    public var weeklyRatePct: Double
    public var targetWeeklyChangeKg: Double
    public var goalReached: Bool
    public var macroProgram: MacroProgram
    public var kcal: Int
    public var protein: Int
    public var fat: Int
    public var carbs: Int
    public var previousKcal: Int?
    public var id: String { date }

    public var leanMassKg: Double? { bodyFatPct.map { trendWeightKg * (1 - $0 / 100) } }
    public var fatMassKg: Double? { bodyFatPct.map { trendWeightKg * $0 / 100 } }
}

public enum Coach {
    /// Maior mudança de calorias de uma semana para outra sem troca de objetivo.
    public static let maxWeeklyKcalChange = 300
    public static let kcalFloor = 1200.0

    /// Ritmo recomendado em % do peso por semana (positivo).
    public static func recommendedRatePct(_ p: Profile) -> Double {
        switch p.goal {
        case .bulk: p.trainingLevel.monthlyGainPct / (30.0 / 7)
        case .cut: TargetsMath.cutWeeklyLossPct
        case .recomp: 0
        }
    }

    /// Faixa permitida no seletor de ritmo.
    public static func rateRange(_ goal: Goal) -> ClosedRange<Double> {
        switch goal {
        case .bulk: 0.05...0.5
        case .cut: 0.1...1.25
        case .recomp: 0...0
        }
    }

    /// Ritmo em % do peso/semana com sinal, e se o peso alvo já foi alcançado (aí vira manutenção).
    public static func rate(_ p: Profile, weightKg: Double) -> (pct: Double, goalReached: Bool) {
        if let goalKg = p.goalWeightKg, goalKg > 0 {
            if p.goal == .bulk, weightKg >= goalKg { return (0, true) }
            if p.goal == .cut, weightKg <= goalKg { return (0, true) }
        }
        let magnitude = p.weeklyRatePct.map { min(max($0, rateRange(p.goal).lowerBound), rateRange(p.goal).upperBound) }
            ?? recommendedRatePct(p)
        var pct = p.goal == .cut ? -magnitude : p.goal == .bulk ? magnitude : 0
        // Perto do peso alvo, não passa dele na última semana.
        if let goalKg = p.goalWeightKg, goalKg > 0, weightKg > 0, pct != 0 {
            let remainingPct = (goalKg - weightKg) / weightKg * 100
            if abs(remainingPct) < abs(pct) { pct = remainingPct }
        }
        return (pct, false)
    }

    /// Peso usado para a proteína. Com % de gordura alta (acima de 25% nos homens e 35% nas mulheres) a massa magra
    /// manda: gordura não precisa de proteína. Abaixo disso vale o peso todo, como no MacroFactor.
    public static func proteinBasisKg(weightKg: Double, bodyFatPct: Double?, sex: Sex) -> Double {
        guard let bf = bodyFatPct, bf > 0, bf < 70 else { return weightKg }
        let reference = sex == .male ? 0.25 : 0.35
        return min(weightKg, weightKg * (1 - bf / 100) / (1 - reference))
    }

    /// Divide as calorias: proteína primeiro, gordura pelo programa (nunca abaixo de 0,6 g/kg), o resto em carboidrato.
    public static func macros(kcal: Double, profile p: Profile, weightKg: Double, bodyFatPct: Double?)
        -> (protein: Double, fat: Double, carbs: Double) {
        let program = p.macroProgram ?? .balanced
        let protein = p.proteinPerKg * proteinBasisKg(weightKg: weightKg, bodyFatPct: bodyFatPct, sex: p.sex)
        let fatFloor = 0.6 * weightKg
        var fat = max(kcal * program.fatShare / 9, fatFloor)
        var carbs = (kcal - protein * 4 - fat * 9) / 4
        if program == .lowCarb {
            let carbCap = kcal * 0.30 / 4
            if carbs > carbCap {
                fat += (carbs - carbCap) * 4 / 9
                carbs = carbCap
            }
        }
        if carbs < 0 {
            // Calorias muito baixas: mantém a proteína e o mínimo de gordura; o carboidrato zera.
            fat = max(fatFloor, (kcal - protein * 4) / 9)
            carbs = 0
        }
        return (protein, fat, carbs)
    }

    /// Calorias pelo gasto e pelo ritmo, com o mesmo teto de superávit/déficit de antes.
    public static func kcal(tdee: Double, ratePct: Double, weightKg: Double) -> Double {
        let weeklyKg = ratePct / 100 * weightKg
        var delta = weeklyKg * TargetsMath.kcalPerKg / 7
        delta = min(max(delta, -tdee * 0.3), tdee * 0.2)
        return max(tdee + delta, kcalFloor)
    }

    /// % de gordura atual: medições das últimas 2 semanas (mediana); senão projeta a última pela mudança de peso.
    public static func estimateBodyFat(readings: [BodyFatReading], trendWeightKg: Double, weightOn: (String) -> Double?,
                                       previous: CheckIn?, profile: Profile, today: String)
        -> (pct: Double?, source: CheckIn.BodyFatSource) {
        let now = CivilDay.number(today)
        let valid = readings.filter { $0.pct >= 3 && $0.pct <= 60 && CivilDay.number($0.date) <= now }
        let recent = valid.filter { now - CivilDay.number($0.date) < 14 }.map(\.pct)
        if let m = BodyComposition.median(recent) { return (m, .measured) }
        if let prev = previous, let bf = prev.bodyFatPct {
            return (BodyComposition.project(bodyFatPct: bf, fromWeightKg: prev.trendWeightKg, toWeightKg: trendWeightKg), .projected)
        }
        if let last = valid.max(by: { $0.date < $1.date }) {
            let from = weightOn(last.date) ?? trendWeightKg
            return (BodyComposition.project(bodyFatPct: last.pct, fromWeightKg: from, toWeightKg: trendWeightKg), .projected)
        }
        if let bf = profile.bodyFatPct, bf > 0, bf < 70 { return (bf, .profile) }
        return (nil, .unknown)
    }

    /// Faz o check-in: revisa peso e gordura, usa o gasto adaptativo e recalcula calorias e macros.
    public static func checkIn(profile p: Profile, expenditure: ExpenditureEstimate, trendWeightKg: Double,
                               bodyFat: (pct: Double?, source: CheckIn.BodyFatSource),
                               previous: CheckIn?, today: String) -> CheckIn {
        let weight = trendWeightKg
        let (pct, reached) = rate(p, weightKg: weight)
        let program = p.macroProgram ?? .balanced
        var kcal = kcal(tdee: Double(expenditure.tdee), ratePct: pct, weightKg: weight)
        // Sem troca de objetivo, a meta não muda mais que 300 kcal de uma semana para outra.
        if let prev = previous, prev.goal == p.goal, !reached, !prev.goalReached {
            let limit = Double(maxWeeklyKcalChange)
            kcal = min(max(kcal, Double(prev.kcal) - limit), Double(prev.kcal) + limit)
        }
        let m = macros(kcal: kcal, profile: p, weightKg: weight, bodyFatPct: bodyFat.pct)
        let total = m.protein * 4 + m.fat * 9 + m.carbs * 4
        return CheckIn(
            date: today,
            trendWeightKg: (weight * 100).rounded() / 100,
            weeklyChangeKg: expenditure.weeklyChangeKg,
            bodyFatPct: bodyFat.pct.map { ($0 * 10).rounded() / 10 },
            bodyFatSource: bodyFat.source,
            tdee: expenditure.tdee,
            calibrated: expenditure.isCalibrated,
            avgIntake: expenditure.avgIntake,
            loggedDays: expenditure.loggedDays,
            goal: p.goal,
            weeklyRatePct: pct,
            targetWeeklyChangeKg: pct / 100 * weight,
            goalReached: reached,
            macroProgram: program,
            kcal: Int(total.rounded()),
            protein: Int(m.protein.rounded()),
            fat: Int(m.fat.rounded()),
            carbs: Int(m.carbs.rounded()),
            previousKcal: previous?.kcal
        )
    }

    /// Metas do dia a partir do último check-in. Se o objetivo, o ritmo, o peso alvo, a proteína ou o programa
    /// mudaram depois dele, recalcula na hora com o mesmo gasto.
    public static func targets(profile p: Profile, last c: CheckIn) -> Targets {
        let (pct, _) = rate(p, weightKg: c.trendWeightKg)
        let program = p.macroProgram ?? .balanced
        var kcal = Double(c.kcal)
        let sameEnergy = p.goal == c.goal && abs(pct - c.weeklyRatePct) < 0.001
        if !sameEnergy {
            kcal = Self.kcal(tdee: Double(c.tdee), ratePct: pct, weightKg: c.trendWeightKg)
        }
        let m = macros(kcal: kcal, profile: p, weightKg: c.trendWeightKg, bodyFatPct: c.bodyFatPct)
        let sameMacros = sameEnergy && program == c.macroProgram
            && Int(m.protein.rounded()) == c.protein
        if sameMacros {
            return Targets(tdee: c.tdee, tdeeSource: .checkIn, kcal: c.kcal, protein: c.protein, fat: c.fat, carbs: c.carbs,
                           proteinPerMeal: Int((Double(c.protein) / Double(max(1, p.mealsPerDay))).rounded()))
        }
        let total = m.protein * 4 + m.fat * 9 + m.carbs * 4
        return Targets(tdee: c.tdee, tdeeSource: .checkIn, kcal: Int(total.rounded()), protein: Int(m.protein.rounded()),
                       fat: Int(m.fat.rounded()), carbs: Int(m.carbs.rounded()),
                       proteinPerMeal: Int((m.protein / Double(max(1, p.mealsPerDay))).rounded()))
    }

    /// Metas antes do primeiro check-in: gasto atual (fórmula ou já adaptativo) e ritmo do perfil.
    public static func liveTargets(profile p: Profile, expenditure: ExpenditureEstimate, weightKg: Double, bodyFatPct: Double?) -> Targets {
        let (pct, _) = rate(p, weightKg: weightKg)
        let kcal = kcal(tdee: Double(expenditure.tdee), ratePct: pct, weightKg: weightKg)
        let m = macros(kcal: kcal, profile: p, weightKg: weightKg, bodyFatPct: bodyFatPct)
        let total = m.protein * 4 + m.fat * 9 + m.carbs * 4
        return Targets(tdee: expenditure.tdee, tdeeSource: expenditure.isAdaptive ? .adaptive : .formula,
                       kcal: Int(total.rounded()), protein: Int(m.protein.rounded()), fat: Int(m.fat.rounded()),
                       carbs: Int(m.carbs.rounded()), proteinPerMeal: Int((m.protein / Double(max(1, p.mealsPerDay))).rounded()))
    }

    /// Metas só pela fórmula (prévia da configuração do perfil).
    public static func formulaTargets(profile p: Profile, today: Date = .now) -> Targets {
        let f = Int(TargetsMath.formulaTdee(p, today: today).rounded())
        let e = ExpenditureEstimate(tdee: f, formulaTdee: f, series: [], loggedDays: 0, weighIns: 0, avgIntake: nil,
                                    weeklyChangeKg: 0, updatedDays: 0)
        return liveTargets(profile: p, expenditure: e, weightKg: p.weightKg, bodyFatPct: p.bodyFatPct)
    }

    /// Check-in disponível: 7 dias depois do último, ou no dia escolhido se já passaram 4 dias.
    /// O primeiro aparece depois de uma semana de dados.
    public static func isDue(last: CheckIn?, firstDataDate: String?, weekday: Int?, today: String) -> Bool {
        let now = CivilDay.number(today)
        guard let last else {
            guard let first = firstDataDate else { return false }
            return now - CivilDay.number(first) >= 6
        }
        let days = now - CivilDay.number(last.date)
        if days >= 7 { return true }
        return days >= 4 && CivilDay.weekday(today) == (weekday ?? 2)
    }

    /// Dias até o próximo check-in (0 = hoje).
    public static func daysUntilCheckIn(last: CheckIn?, weekday: Int?, today: String) -> Int {
        let now = CivilDay.number(today)
        for ahead in 0...7 {
            let key = CivilDay.key(now + ahead)
            guard let last else { return 0 }
            let days = now + ahead - CivilDay.number(last.date)
            if days >= 7 || (days >= 4 && CivilDay.weekday(key) == (weekday ?? 2)) { return ahead }
        }
        return 7
    }

    public static func weekdayName(_ weekday: Int) -> String {
        ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"][min(max(weekday, 1), 7) - 1]
    }

    private static func signedGrams(_ kg: Double) -> String {
        let g = Int((kg * 1000).rounded())
        return "\(g > 0 ? "+" : "")\(g) g"
    }

    /// Explica o check-in em linguagem simples.
    public static func explain(_ c: CheckIn, sex: Sex) -> [String] {
        var lines: [String] = []
        lines.append("Peso de tendência: \(formatNumber(c.trendWeightKg, digits: 1)) kg (\(signedGrams(c.weeklyChangeKg)) por semana nas últimas 3 semanas). A tendência ignora água, sal e intestino.")
        if let bf = c.bodyFatPct, let lean = c.leanMassKg, let fat = c.fatMassKg {
            let how: String
            switch c.bodyFatSource {
            case .measured: how = "mediana das medições das últimas 2 semanas"
            case .projected: how = "última medição ajustada pela mudança de peso"
            case .profile: how = "valor do perfil"
            case .unknown: how = ""
            }
            lines.append("Gordura corporal: \(formatNumber(bf, digits: 1))% (\(how)). Massa magra \(formatNumber(lean, digits: 1)) kg, gordura \(formatNumber(fat, digits: 1)) kg.")
        } else {
            lines.append("Sem % de gordura: o app usa a média típica para converter peso em energia. Registre uma medição para metas mais precisas.")
        }
        if let avg = c.avgIntake {
            lines.append("Gasto diário: \(c.tdee) kcal. Você comeu em média \(avg) kcal em \(c.loggedDays) dias registrados e o peso de tendência mudou \(signedGrams(c.weeklyChangeKg)) por semana; o app ajusta o gasto um pouco por dia até os dois baterem.\(c.calibrated ? "" : " Ainda está calibrando.")")
        } else {
            lines.append("Gasto diário: \(c.tdee) kcal pela fórmula. Registre o diário e o peso para o app aprender o seu gasto real.")
        }
        if c.goalReached {
            lines.append("Você chegou ao peso alvo: as calorias foram para manutenção. Escolha um novo alvo na Estratégia quando quiser.")
        } else if c.weeklyRatePct == 0 {
            lines.append("Objetivo de manutenção/recomposição: calorias iguais ao gasto.")
        } else {
            let verb = c.weeklyRatePct > 0 ? "ganhar" : "perder"
            lines.append("Ritmo: \(verb) \(formatNumber(abs(c.weeklyRatePct), digits: 2))% do peso por semana (\(signedGrams(c.targetWeeklyChangeKg))). \(c.weeklyRatePct > 0 ? "Superávit" : "Déficit") de \(abs(c.kcal - c.tdee)) kcal por dia (cerca de 7.700 kcal por kg).")
        }
        if let prev = c.previousKcal, prev != c.kcal {
            let d = c.kcal - prev
            lines.append("Meta de calorias: \(prev) → \(c.kcal) kcal (\(d > 0 ? "+" : "")\(d)). Mudanças grandes entram aos poucos, no máximo \(maxWeeklyKcalChange) kcal por semana.")
        }
        lines.append("Proteína: \(c.protein) g primeiro. Gordura \(c.fat) g (\(c.macroProgram.label.lowercased()), mínimo 0,6 g/kg). Carboidrato: o resto, \(c.carbs) g.")
        lines.append("Cada semana vale por si: o app não cobra a semana que passou do alvo nem compensa a que ficou abaixo.")
        return lines
    }
}
