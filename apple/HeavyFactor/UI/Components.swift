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

/// Barra de progresso com cor do macro; passa de 100% fica com contorno de alerta.
struct ProgressBar: View {
    var value: Double
    var goal: Double
    var color: Color
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let pct = goal > 0 ? min(value / goal, 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color.gradient).frame(width: max(height, geo.size.width * pct))
            }
            .overlay {
                if goal > 0, value > goal * 1.05 {
                    Capsule().strokeBorder(.orange, lineWidth: 1.5)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(value)) de \(Int(goal))")
    }
}

/// Anel de calorias.
struct Ring: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary).fitting()
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(formatNumber(value)).font(.title3.weight(.bold)).monospacedDigit()
                Text("/\(formatNumber(goal)) \(unit)").font(.caption).foregroundStyle(.secondary)
            }
            .fitting(1, scale: 0.5)
            ProgressBar(value: value, goal: goal, color: color, height: 6)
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
        // Numa linha só quando cabe; senão os açúcares descem para uma segunda linha, sem cortar nenhum valor
        // (o açúcar adicionado aparecia como "Aç+…" nos alimentos com nome comprido).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                macros
                sugars
                if let suffix { Text(suffix).foregroundStyle(.secondary) }
            }
            .fixedSize()
            VStack(alignment: .trailing, spacing: 1) {
                HStack(spacing: 6) { macros }.fixedSize()
                HStack(spacing: 6) {
                    sugars
                    if let suffix { Text(suffix).foregroundStyle(.secondary) }
                }
                .fixedSize()
            }
        }
        .font(font)
        .monospacedDigit()
    }

    @ViewBuilder private var macros: some View {
        part("P", n[.protein] ?? 0, MacroColor.protein)
        part("C", n[.carbs] ?? 0, MacroColor.carbs)
        part("G", n[.fat] ?? 0, MacroColor.fat)
    }

    /// Açúcar natural (fruta, leite) em rosa claro; adicionado em rosa forte, com "+".
    @ViewBuilder private var sugars: some View {
        if let natural = n.naturalSugar, natural > 0 || n.addedSugar == 0 { part("Aç", natural, MacroColor.sugarNatural) }
        if n.addedSugar > 0 { part("Aç+", n.addedSugar, MacroColor.sugar) }
    }

    private func part(_ letter: String, _ v: Double, _ color: Color) -> some View {
        Text("\(letter) \(formatNumber(v, digits: v < 10 && v > 0 && v.rounded() != v ? 1 : 0))")
            .fontWeight(.semibold)
            .foregroundStyle(color)
    }
}
