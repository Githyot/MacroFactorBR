import Foundation

/// Meta de passos sugerida pelo objetivo e pela idade.
///
/// - Mortalidade cai até ~8–10 mil passos/dia abaixo de 60 anos e ~6–8 mil a partir dos 60, depois estabiliza
///   (Paluch et al., Lancet Public Health 2022, 15 coortes).
/// - Na perda de peso, mais passos aumentam o gasto sem atrapalhar o treino; ~10 mil é o alvo usual
///   (o gasto não-exercício cai durante a dieta, e os passos ajudam a segurar).
/// - No ganho de massa, não precisa subir: passos demais só comem o superávit.
public enum StepGoal {
    public static func suggested(goal: Goal, age: Int) -> Int {
        let health = age >= 60 ? 7_000 : 8_000
        switch goal {
        case .cut: return age >= 60 ? 9_000 : 10_000
        case .recomp: return health + 1_000
        case .bulk: return health
        }
    }

    public static func reason(goal: Goal, age: Int) -> String {
        let base = age >= 60
            ? "A partir dos 60 anos, o benefício para a saúde estabiliza entre 6 e 8 mil passos por dia."
            : "Abaixo dos 60 anos, o benefício para a saúde estabiliza entre 8 e 10 mil passos por dia."
        switch goal {
        case .cut: return base + " Na perda de peso, um pouco mais de passos ajuda a manter o gasto, que tende a cair durante a dieta."
        case .recomp: return base + " Na recomposição, um pouco acima disso ajuda sem atrapalhar o treino."
        case .bulk: return base + " No ganho de massa não precisa passar disso: passos demais gastam o superávit."
        }
    }
}
