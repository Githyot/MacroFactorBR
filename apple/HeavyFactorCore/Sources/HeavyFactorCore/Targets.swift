import Foundation

// Cálculo de gasto energético e metas diárias, com foco em hipertrofia.
// Mesmas fórmulas de src/domain/targets.ts do app em TypeScript.

public enum Sex: String, Codable, CaseIterable, Sendable {
    case male, female
    public var label: String { self == .male ? "Masculino" : "Feminino" }
}

public enum ActivityLevel: String, Codable, CaseIterable, Sendable {
    case sedentary, light, moderate, high, athlete

    public var factor: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .high: 1.725
        case .athlete: 1.9
        }
    }

    public var label: String {
        switch self {
        case .sedentary: "Sedentário (sem treino)"
        case .light: "Leve (treino 1–3x/semana)"
        case .moderate: "Moderado (treino 3–5x/semana)"
        case .high: "Alto (treino 6–7x/semana)"
        case .athlete: "Atleta (2 treinos/dia)"
        }
    }
}

public enum Goal: String, Codable, CaseIterable, Sendable {
    case bulk, recomp, cut

    public var label: String {
        switch self {
        case .bulk: "Ganho de massa magra"
        case .recomp: "Recomposição"
        case .cut: "Definição"
        }
    }

    public var description: String {
        switch self {
        case .bulk: "Superávit pequeno (5–15%), calculado pela taxa de ganho do seu nível"
        case .recomp: "Calorias de manutenção"
        case .cut: "Déficit para perder ~0,75% do peso por semana, proteína alta"
        }
    }
}

public enum TrainingLevel: String, Codable, CaseIterable, Sendable {
    case beginner, intermediate, advanced

    public var label: String {
        switch self {
        case .beginner: "Iniciante (< 1 ano)"
        case .intermediate: "Intermediário (1–3 anos)"
        case .advanced: "Avançado (> 3 anos)"
        }
    }

    /// Ganho alvo no bulk, em % do peso por mês (Aragon/Helms).
    public var monthlyGainPct: Double {
        switch self {
        case .beginner: 1.25
        case .intermediate: 0.75
        case .advanced: 0.375
        }
    }

    public var rangeDescription: String {
        switch self {
        case .beginner: "1–1,5% do peso por mês"
        case .intermediate: "0,5–1% do peso por mês"
        case .advanced: "0,25–0,5% do peso por mês"
        }
    }
}

public struct Profile: Codable, Equatable, Sendable {
    public var name: String
    public var sex: Sex
    public var birthDate: Date
    public var heightCm: Double
    public var weightKg: Double
    public var bodyFatPct: Double?
    public var activity: ActivityLevel
    public var goal: Goal
    /// Gramas de proteína por kg de peso corporal.
    public var proteinPerKg: Double
    public var mealsPerDay: Int
    public var trainingLevel: TrainingLevel
    public var trainingDays: Int
    /// Mais carboidrato nos dias de treino, mesma média semanal.
    public var carbCycling: Bool
    /// Ajuste acumulado pelos check-ins (kcal/dia).
    public var kcalAdjustment: Double
    /// Peso alvo: ao chegar nele o plano vira manutenção.
    public var goalWeightKg: Double?
    /// Ritmo escolhido, em % do peso por semana (sempre positivo; o objetivo dá o sinal). Vazio = recomendado.
    public var weeklyRatePct: Double?
    /// Divisão de gordura e carboidrato depois da proteína.
    public var macroProgram: MacroProgram?
    /// Dia do check-in semanal (1 = domingo … 7 = sábado). Vazio = segunda.
    public var checkInWeekday: Int?

    public init(
        name: String = "",
        sex: Sex = .male,
        birthDate: Date = Calendar.current.date(byAdding: .year, value: -25, to: .now) ?? .now,
        heightCm: Double = 175,
        weightKg: Double = 75,
        bodyFatPct: Double? = nil,
        activity: ActivityLevel = .moderate,
        goal: Goal = .bulk,
        proteinPerKg: Double = Profile.defaultProteinPerKg,
        mealsPerDay: Int = 4,
        trainingLevel: TrainingLevel = .intermediate,
        trainingDays: Int = 4,
        carbCycling: Bool = false,
        kcalAdjustment: Double = 0,
        goalWeightKg: Double? = nil,
        weeklyRatePct: Double? = nil,
        macroProgram: MacroProgram? = nil,
        checkInWeekday: Int? = nil
    ) {
        self.name = name
        self.sex = sex
        self.birthDate = birthDate
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.bodyFatPct = bodyFatPct
        self.activity = activity
        self.goal = goal
        self.proteinPerKg = proteinPerKg
        self.mealsPerDay = mealsPerDay
        self.trainingLevel = trainingLevel
        self.trainingDays = trainingDays
        self.carbCycling = carbCycling
        self.kcalAdjustment = kcalAdjustment
        self.goalWeightKg = goalWeightKg
        self.weeklyRatePct = weeklyRatePct
        self.macroProgram = macroProgram
        self.checkInWeekday = checkInWeekday
    }

    public static let defaultProteinPerKg = 2.0
}

public enum TargetsMath {
    public static let kcalPerKg = 7700.0
    /// Perda alvo na definição: ~0,75% do peso por semana preserva massa magra.
    public static let cutWeeklyLossPct = 0.75
    /// Dose por refeição associada à máxima síntese proteica.
    public static let proteinPerMealPerKg = 0.4

    public static func age(birthDate: Date, today: Date = .now, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: birthDate, to: today).year ?? 0
    }

    /// Taxa metabólica basal: Katch-McArdle se houver % de gordura, senão Mifflin-St Jeor.
    public static func bmr(_ p: Profile, today: Date = .now) -> Double {
        if let bf = p.bodyFatPct, bf > 0, bf < 70 {
            let lean = p.weightKg * (1 - bf / 100)
            return 370 + 21.6 * lean
        }
        let base = 10 * p.weightKg + 6.25 * p.heightCm - 5 * Double(age(birthDate: p.birthDate, today: today))
        return p.sex == .male ? base + 5 : base - 161
    }

    public static func formulaTdee(_ p: Profile, today: Date = .now) -> Double {
        bmr(p, today: today) * p.activity.factor
    }

    /// Variação de peso semanal desejada (kg/semana; negativa na definição).
    public static func targetWeeklyChangeKg(_ p: Profile) -> Double {
        switch p.goal {
        case .bulk: p.weightKg * p.trainingLevel.monthlyGainPct / 100 / (30.0 / 7)
        case .cut: -(p.weightKg * cutWeeklyLossPct) / 100
        case .recomp: 0
        }
    }

    /// Superávit/déficit diário limitado à faixa recomendada (bulk +5 a 15%; definição até −25%).
    public static func energyDelta(_ p: Profile, tdee: Double) -> Double {
        let raw = targetWeeklyChangeKg(p) * kcalPerKg / 7
        switch p.goal {
        case .bulk: return min(max(raw, tdee * 0.05), tdee * 0.15)
        case .cut: return max(min(raw, -tdee * 0.1), -tdee * 0.25)
        case .recomp: return 0
        }
    }
}

/// Meta de fibra: 14 g a cada 1.000 kcal (Dietary Guidelines for Americans / IOM), mínimo 20 g.
public enum FiberGoal {
    public static func grams(kcal: Double) -> Double { max(20, (kcal * 14 / 1000).rounded()) }
}

public struct Targets: Equatable, Sendable {
    public enum Source: Sendable { case formula, adaptive, checkIn }
    public var tdee: Int
    public var tdeeSource: Source
    public var kcal: Int
    public var protein: Int
    public var fat: Int
    public var carbs: Int
    public var proteinPerMeal: Int

    public init(tdee: Int, tdeeSource: Source, kcal: Int, protein: Int, fat: Int, carbs: Int, proteinPerMeal: Int) {
        self.tdee = tdee
        self.tdeeSource = tdeeSource
        self.kcal = kcal
        self.protein = protein
        self.fat = fat
        self.carbs = carbs
        self.proteinPerMeal = proteinPerMeal
    }

    public static func compute(_ p: Profile, adaptiveTdee: Double? = nil, today: Date = .now) -> Targets {
        let tdee = adaptiveTdee ?? TargetsMath.formulaTdee(p, today: today)
        // Ajustes de check-in só valem sobre a fórmula: o gasto adaptativo já é o valor real.
        let kcal = tdee + TargetsMath.energyDelta(p, tdee: tdee) + (adaptiveTdee == nil ? p.kcalAdjustment : 0)
        let protein = p.proteinPerKg * p.weightKg
        // Gordura: 25% das calorias, nunca abaixo de 0,6 g/kg (saúde hormonal).
        let fat = max(kcal * 0.25 / 9, 0.6 * p.weightKg)
        let carbs = max(0, (kcal - protein * 4 - fat * 9) / 4)
        let perMeal = protein / Double(max(1, p.mealsPerDay))
        return Targets(
            tdee: Int(tdee.rounded()),
            tdeeSource: adaptiveTdee == nil ? .formula : .adaptive,
            kcal: Int(kcal.rounded()),
            protein: Int(protein.rounded()),
            fat: Int(fat.rounded()),
            carbs: Int(carbs.rounded()),
            proteinPerMeal: Int(perMeal.rounded())
        )
    }

    /// Ciclo de carboidrato: +10% de kcal (em carboidrato) no dia de treino; o descanso compensa.
    public func forDay(_ p: Profile, isTrainingDay: Bool) -> (kcal: Int, carbs: Int) {
        guard p.carbCycling else { return (kcal, carbs) }
        let days = Double(min(6, max(1, p.trainingDays)))
        let plus = Double(kcal) * 0.1
        let delta = isTrainingDay ? plus : -(plus * days) / (7 - days)
        let c = max(0, Double(carbs) + delta / 4)
        return (Int((Double(kcal) + (c - Double(carbs)) * 4).rounded()), Int(c.rounded()))
    }

    /// Faixa de proteína por refeição que maximiza a síntese muscular (0,3–0,4 g/kg).
    public static func proteinPerMealRange(weightKg: Double) -> ClosedRange<Int> {
        Int((0.3 * weightKg).rounded())...Int((TargetsMath.proteinPerMealPerKg * weightKg).rounded())
    }

    /// Explica cada número da meta em linguagem simples.
    public func explanation(for p: Profile, today: Date = .now) -> [String] {
        let adj = tdeeSource == .formula ? Int(p.kcalAdjustment.rounded()) : 0
        let delta = kcal - tdee - adj
        var lines: [String] = []
        if tdeeSource == .adaptive {
            lines.append("Gasto diário estimado: \(tdee) kcal, calculado pelo seu peso e pelo que você comeu.")
        } else {
            let bmr = Int(TargetsMath.bmr(p, today: today).rounded())
            lines.append("Gasto diário estimado: \(tdee) kcal (taxa basal \(bmr) kcal × fator de atividade \(formatNumber(p.activity.factor, digits: 3))).")
        }
        let weeklyG = Int((TargetsMath.targetWeeklyChangeKg(p) * 1000).rounded())
        switch p.goal {
        case .bulk:
            lines.append("Superávit de \(delta) kcal para ganhar \(p.trainingLevel.rangeDescription) (\(weeklyG) g por semana), ritmo que favorece massa magra.")
        case .cut:
            lines.append("Déficit de \(-delta) kcal para perder cerca de \(-weeklyG) g por semana.")
        case .recomp:
            lines.append("Calorias de manutenção: o treino e a proteína alta fazem a recomposição.")
        }
        if adj != 0 { lines.append("Ajuste dos check-ins semanais: \(adj > 0 ? "+" : "")\(adj) kcal.") }
        lines.append("Proteína: \(formatNumber(p.proteinPerKg, digits: 1)) g × \(formatNumber(p.weightKg, digits: 1)) kg = \(protein) g (faixa com melhor evidência para hipertrofia: 1,6–2,2 g/kg).")
        lines.append("Gordura: \(fat) g, pelo menos 25% das calorias e 0,6 g/kg para a saúde hormonal.")
        lines.append("Carboidrato: o restante, \(carbs) g, combustível para o treino.")
        return lines
    }
}
