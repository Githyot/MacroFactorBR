import Foundation

/// Meta diária de água (bebidas) para quem treina.
///
/// - Base: 35 ml por kg de peso, nunca abaixo da ingestão adequada da EFSA (2010) só em bebidas:
///   2,5 L/dia de água total para homens e 2,0 L para mulheres, dos quais ~80% vêm de bebidas (2,0 L e 1,6 L).
/// - Dia de treino: +500 ml. O ACSM (Sawka et al., 2007) recomenda repor o suor, que fica entre 0,5 e 2 L
///   por hora de exercício; uma sessão típica de musculação perde perto de 0,5 L.
/// - Conferência prática: urina amarelo-clara ao longo do dia indica boa hidratação.
public enum WaterGoal {
    public static let trainingExtraMl = 500

    public static func ml(weightKg: Double, sex: Sex, trainingDay: Bool) -> Int {
        let floor = sex == .male ? 2_000.0 : 1_600.0
        let base = max(35 * weightKg, floor)
        let total = base + (trainingDay ? Double(trainingExtraMl) : 0)
        return Int((total / 100).rounded() * 100)
    }

    public static func reason(weightKg: Double, sex: Sex, trainingDay: Bool) -> String {
        let base = "35 ml por kg de peso, com mínimo de \(sex == .male ? "2,0" : "1,6") L em bebidas (EFSA, 2010)."
        let extra = trainingDay
            ? " Hoje é dia de treino: +500 ml para repor o suor (ACSM, 2007)."
            : " Em dia de treino a meta sobe 500 ml para repor o suor (ACSM, 2007)."
        return base + extra + " Urina amarelo-clara ao longo do dia é um bom sinal; calor e cardio longo pedem mais."
    }
}
