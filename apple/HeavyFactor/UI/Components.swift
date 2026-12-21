import HeavyFactorCore
import SwiftUI

/// Grade que usa duas colunas e cai para uma quando o conteúdo não cabe (tela estreita ou letra grande).
struct AdaptiveGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    var minColumnWidth: CGFloat = 150
    @ViewBuilder var content: Content

    var body: some View {
        let columns: [GridItem] = typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: minColumnWidth), spacing: Layout.gap)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: Layout.gap) { content }
    }
}

/// Passou da meta a ponto de pintar de vermelho? Macros têm folga de 5% (acertar o grama é difícil);
/// calorias usam folga zero, igual ao "acima" do anel.
enum GoalStatus {
    static func isOver(_ value: Double, goal: Double, tolerance: Double = 0.05) -> Bool {
        goal > 0 && value > goal * (1 + tolerance)
    }
}

/// Barra de progresso com cor do macro. Passou da meta fica vermelha, a menos que passar seja bom
/// (`overIsBad: false`: proteína, fibra, água), quando continua na cor normal.
struct ProgressBar: View {
    var value: Double
    var goal: Double
    var color: Color
    var height: CGFloat = 8
    var overIsBad = true
    var tolerance = 0.05

    var body: some View {
        GeometryReader { geo in
            let pct = goal > 0 ? min(value / goal, 1) : 0
            let over = overIsBad && GoalStatus.isOver(value, goal: goal, tolerance: tolerance)
            let fill = over ? Color.red : color
            ZStack(alignment: .leading) {
                Capsule().fill(fill.opacity(0.18))
                Capsule().fill(fill.gradient).frame(width: max(height, geo.size.width * pct))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(value)) de \(Int(goal))")
    }
}

/// Anel de calorias. Passou de 100% fica todo vermelho.
struct Ring: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 14
    var overColor: Color? = nil

    var body: some View {
        let c = (progress > 1 ? overColor : nil) ?? color
        ZStack {
            Circle().stroke(c.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(c.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.smooth, value: progress)
        }
        .padding(lineWidth / 2)
    }
}

/// Célula de macro: nome, consumido/meta e barra. Usada nas grades do Painel e do Diário.
struct MacroCell: View {
    var label: String
    var value: Double
    var goal: Double
    var unit: String = "g"
    var color: Color
    /// Proteína é mínimo: passar é bom e não fica vermelho.
    var overIsBad = true

    private var over: Bool { overIsBad && GoalStatus.isOver(value, goal: goal) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if over {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)).foregroundStyle(.red)
                } else {
                    Circle().fill(color).frame(width: 8, height: 8)
                }
                Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary).fitting()
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(formatNumber(value)).font(.title3.weight(.bold)).monospacedDigit()
                    .foregroundStyle(over ? Color.red : Color.primary)
                Text("/\(formatNumber(goal)) \(unit)").font(.caption).foregroundStyle(.secondary)
            }
            .fitting(1, scale: 0.5)
            ProgressBar(value: value, goal: goal, color: color, height: 6, overIsBad: overIsBad)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Bloco pequeno de estatística (rótulo em cima, número grande, detalhe embaixo).
struct StatTile: View {
    var title: String
    var value: String
    var detail: String?
    var symbol: String
    var color: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .fitting()
            Text(value).font(.title2.weight(.bold)).monospacedDigit().fitting(1, scale: 0.5)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).fitting(2, scale: 0.8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .glassCard(padding: 14)
    }
}

struct SectionTitle: View {
    var title: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer(minLength: 8)
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(.secondary).fitting() }
        }
        .padding(.horizontal, 4)
    }
}

/// Campo numérico com vírgula (teclado decimal brasileiro).
struct DecimalField: View {
    var title: String
    @Binding var value: Double?
    var unit: String

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            Text(title).fitting()
            Spacer(minLength: 8)
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .frame(minWidth: 60, maxWidth: 110)
                .onChange(of: text) { _, new in
                    value = Double(new.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
                }
            Text(unit).foregroundStyle(.secondary).frame(minWidth: 28, alignment: .leading)
        }
        .onAppear { text = display(value) }
        // Valor mudou por fora (botão de porção, leitura da foto): atualiza o texto.
        .onChange(of: value) { _, new in
            if !focused { text = display(new) }
        }
    }

    private func display(_ v: Double?) -> String {
        v.map { formatNumber($0, digits: 2) }?.replacingOccurrences(of: ".", with: "") ?? ""
    }
}

extension Dictionary where Key == NutrientKey, Value == Double {
    /// Açúcar para mostrar nas listas: o adicionado do rótulo; sem ele, o total. A TACO não tem açúcar (nil).
    var sugarForDisplay: Double? { self[.addedSugars] ?? self[.sugars] }

    /// Açúcar adicionado (rótulo). Sem a informação, conta como zero: o limite da OMS é só para ele.
    var addedSugar: Double { self[.addedSugars] ?? 0 }

    /// Açúcar natural (fruta, leite): o total menos o adicionado. nil quando a fonte não traz açúcar.
    var naturalSugar: Double? {
        guard let total = self[.sugars] else { return nil }
        return Swift.max(0, total - addedSugar)
    }
}

/// "P 5  C 52  G 2  Aç 1" com a cor de cada macro, para bater o olho e ver o que pesa no alimento.
struct MacroLine: View {
    var n: Nutrients
    var suffix: String? = nil
    var font: Font = .caption2

    var body: some View {
        HStack(spacing: 6) {
            part("P", n[.protein] ?? 0, MacroColor.protein)
            part("C", n[.carbs] ?? 0, MacroColor.carbs)
            part("G", n[.fat] ?? 0, MacroColor.fat)
            // Açúcar natural (fruta, leite) em rosa claro; adicionado em rosa forte, com "+".
            if let natural = n.naturalSugar, natural > 0 || n.addedSugar == 0 { part("Aç", natural, MacroColor.sugarNatural) }
            if n.addedSugar > 0 { part("Aç+", n.addedSugar, MacroColor.sugar) }
            if let suffix { Text(suffix).foregroundStyle(.secondary) }
        }
        .font(font)
        .monospacedDigit()
    }

    private func part(_ letter: String, _ v: Double, _ color: Color) -> some View {
        Text("\(letter) \(formatNumber(v, digits: v < 10 && v > 0 && v.rounded() != v ? 1 : 0))")
            .fontWeight(.semibold)
            .foregroundStyle(color)
    }
}
