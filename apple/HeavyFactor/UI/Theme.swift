import HeavyFactorCore
import SwiftUI

/// Medidas fixas de layout: toda tela usa a mesma margem e o mesmo espaço entre células da grade,
/// para nada encostar na borda nem sair do quadro em telas pequenas (iPhone SE/mini).
enum Layout {
    static let margin: CGFloat = 16
    static let gap: CGFloat = 12
    static let corner: CGFloat = 24
    static let innerCorner: CGFloat = 16
    /// Duas colunas iguais; em telas estreitas ou com letra grande o `AdaptiveGrid` cai para uma.
    static let twoColumns = [GridItem(.flexible(), spacing: gap), GridItem(.flexible(), spacing: gap)]
}

/// Cores por macro (mesmo padrão do app TypeScript: kcal azul, P coral, G amarela, C verde).
enum MacroColor {
    static let kcal = Color(red: 0.25, green: 0.52, blue: 0.96)
    static let protein = Color(red: 0.98, green: 0.45, blue: 0.40)
    static let fat = Color(red: 0.98, green: 0.76, blue: 0.22)
    static let carbs = Color(red: 0.30, green: 0.78, blue: 0.47)
    static let weight = Color(red: 0.62, green: 0.45, blue: 0.95)
    /// Açúcar adicionado (o que conta no limite da OMS): rosa forte.
    static let sugar = Color(red: 0.86, green: 0.16, blue: 0.47)
    /// Açúcar natural (fruta, leite): rosa claro, só informação.
    static let sugarNatural = Color(red: 0.96, green: 0.62, blue: 0.80)
    static let water = Color(red: 0.20, green: 0.68, blue: 0.90)
    /// Sódio (limite, como o açúcar adicionado): cinza-azulado de sal.
    static let sodium = Color(red: 0.45, green: 0.55, blue: 0.68)

    static func of(_ key: NutrientKey) -> Color {
        switch key {
        case .kcal: kcal
        case .protein: protein
        case .fat: fat
        case .carbs: carbs
        case .sugars: sugarNatural
        case .addedSugars: sugar
        case .sodium: sodium
        default: .secondary
        }
    }
}

/// Fundo com cor suave atrás do vidro: sem isso o Liquid Glass fica sem nada para refratar.
struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: scheme == .dark
                ? [Color(red: 0.05, green: 0.06, blue: 0.10), Color(red: 0.10, green: 0.07, blue: 0.14)]
                : [Color(red: 0.93, green: 0.95, blue: 1.0), Color(red: 0.99, green: 0.94, blue: 0.93)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay(alignment: .topTrailing) {
            Circle().fill(MacroColor.kcal.opacity(scheme == .dark ? 0.25 : 0.18))
                .frame(width: 320).blur(radius: 90).offset(x: 120, y: -120)
        }
        .overlay(alignment: .bottomLeading) {
            Circle().fill(MacroColor.protein.opacity(scheme == .dark ? 0.22 : 0.15))
                .frame(width: 300).blur(radius: 90).offset(x: -120, y: 80)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Cartão de vidro (Liquid Glass do iOS 26) com margem interna padrão.
    /// Cartão de conteúdo. É um fundo sólido e leve: o vidro (Liquid Glass) fica nos controles e nas barras,
    /// como a Apple recomenda. Vidro em dezenas de cartões numa lista deixa a rolagem pesada.
    func glassCard(padding: CGFloat = Layout.margin, tint: Color? = nil) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: Layout.corner, style: .continuous)
                shape.fill(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.92))
                    .overlay { if let tint { shape.fill(tint.opacity(0.14)) } }
                    .overlay { shape.strokeBorder(.white.opacity(0.08), lineWidth: 0.5) }
            }
    }

    /// Fundo padrão das telas: degradê + rolagem com margens iguais dos dois lados.
    func screenBackground() -> some View {
        background(AppBackground())
    }

    /// Texto que encolhe em vez de cortar ou vazar da célula.
    func fitting(_ lines: Int = 1, scale: CGFloat = 0.6) -> some View {
        lineLimit(lines).minimumScaleFactor(scale)
    }
}
