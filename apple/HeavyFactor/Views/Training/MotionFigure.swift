import HeavyFactorCore
import SwiftUI

// Animações próprias dos exercícios: boneco "homem músculo" em 3D, desenhado em Canvas.
// A geometria vem pronta do HeavyFactorCore (ExerciseMotion.scene); aqui só se pinta.

extension MotionColor {
    var color: Color { Color(red: r, green: g, blue: b) }
}

enum MotionPainter {
    static func paint(_ frame: MotionFrame, in ctx: inout GraphicsContext) {
        for shape in frame.shapes {
            switch shape {
            case let .poly(pts, fill, stroke, lineWidth, smooth, alpha):
                let path = polygon(pts, smooth: smooth)
                ctx.opacity = alpha
                ctx.fill(path, with: .color(fill.color))
                if let stroke { ctx.stroke(path, with: .color(stroke.color), lineWidth: lineWidth) }
                ctx.opacity = 1
            case let .capsule(a, b, ra, rb, fill):
                ctx.fill(capsule(a, b, ra, rb), with: .color(fill.color))
            case let .circle(c, r, fill, stroke, lineWidth):
                let path = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                ctx.fill(path, with: .color(fill.color))
                if let stroke { ctx.stroke(path, with: .color(stroke.color), lineWidth: lineWidth) }
            case let .lines(list, stroke, lineWidth):
                var path = Path()
                for (a, b) in list {
                    path.move(to: CGPoint(x: a.x, y: a.y))
                    path.addLine(to: CGPoint(x: b.x, y: b.y))
                }
                ctx.stroke(path, with: .color(stroke.color), lineWidth: lineWidth)
            }
        }
    }

    static func polygon(_ q: [P2], smooth: Bool) -> Path {
        var p = Path()
        guard let first = q.first else { return p }
        if !smooth {
            p.move(to: CGPoint(x: first.x, y: first.y))
            for v in q.dropFirst() { p.addLine(to: CGPoint(x: v.x, y: v.y)) }
            p.closeSubpath()
            return p
        }
        let n = q.count, last = q[n - 1]
        p.move(to: CGPoint(x: (last.x + first.x) / 2, y: (last.y + first.y) / 2))
        for i in 0..<n {
            let a = q[i], b = q[(i + 1) % n]
            p.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: CGPoint(x: a.x, y: a.y))
        }
        p.closeSubpath()
        return p
    }

    static func capsule(_ a: P2, _ b: P2, _ ra: Double, _ rb: Double) -> Path {
        let dx = b.x - a.x, dy = b.y - a.y, l = max((dx * dx + dy * dy).squareRoot(), 1e-6)
        let nx = -dy / l, ny = dx / l
        var p = Path()
        p.move(to: CGPoint(x: a.x + nx * ra, y: a.y + ny * ra))
        p.addLine(to: CGPoint(x: b.x + nx * rb, y: b.y + ny * rb))
        p.addLine(to: CGPoint(x: b.x - nx * rb, y: b.y - ny * rb))
        p.addLine(to: CGPoint(x: a.x - nx * ra, y: a.y - ny * ra))
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: a.x - ra, y: a.y - ra, width: 2 * ra, height: 2 * ra))
        p.addEllipse(in: CGRect(x: b.x - rb, y: b.y - rb, width: 2 * rb, height: 2 * rb))
        return p
    }
}

/// Ângulos prontos da câmera.
enum MotionView: String, CaseIterable, Identifiable {
    case side, front, diagonal, back
    var id: String { rawValue }
    var theta: Double {
        switch self {
        case .side: 0
        case .front: 90
        case .diagonal: 35
        case .back: -90
        }
    }
    var label: String {
        switch self {
        case .side: "Lado"
        case .front: "Frente"
        case .diagonal: "Diagonal"
        case .back: "Costas"
        }
    }
}

/// Um quadro da animação (sem tempo correndo): usado nas miniaturas.
struct MotionStill: View {
    var motion: ExerciseMotion
    var exercise: Exercise
    var time: Double = 0
    var theta: Double?
    var variant: MotionVariant?

    var body: some View {
        let mu = MotionLibrary.muscles(for: exercise, variant: variant)
        Canvas { ctx, size in
            let side = min(size.width, size.height)
            ctx.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            MotionPainter.paint(motion.scene(time: time, theta: theta, size: side, primary: mu.primary, secondary: mu.secondary), in: &ctx)
        }
        .background(MotionPalette.bg.color)
    }
}

/// Animação em loop, girável com o dedo.
struct MotionPlayer: View {
    var motion: ExerciseMotion
    var exercise: Exercise
    var showControls = true
    /// Posição dos pés escolhida: só muda os músculos pintados (os quadros já vêm em `motion`).
    var variant: MotionVariant?
    @State private var theta: Double?
    @State private var dragStart: Double?
    @State private var paused = false
    @State private var pausedAt: Double = 0
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var angle: Double { theta ?? motion.cam }

    var body: some View {
        let mu = MotionLibrary.muscles(for: exercise, variant: variant)
        VStack(spacing: 8) {
            TimelineView(.animation(paused: paused || reduceMotion)) { tl in
                let t = paused || reduceMotion ? pausedAt : tl.date.timeIntervalSince(start)
                Canvas { ctx, size in
                    let side = min(size.width, size.height)
                    ctx.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
                    MotionPainter.paint(motion.scene(time: t, theta: angle, size: side, primary: mu.primary, secondary: mu.secondary), in: &ctx)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .background(MotionPalette.bg.color)
            .clipShape(.rect(cornerRadius: Layout.innerCorner))
            .simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { g in
                        // só gira com arrasto na horizontal; na vertical a tela continua rolando
                        guard dragStart != nil || abs(g.translation.width) > abs(g.translation.height) else { return }
                        if dragStart == nil { dragStart = angle }
                        theta = (dragStart ?? angle) - g.translation.width * 0.6
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .onTapGesture {
                if paused { start = Date.now.addingTimeInterval(-pausedAt) } else { pausedAt = Date.now.timeIntervalSince(start) }
                paused.toggle()
            }
            .overlay(alignment: .bottomTrailing) {
                if paused {
                    Image(systemName: "pause.fill").font(.caption).padding(8).foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("Animação de \(exercise.name). Arraste para girar; toque para pausar.")
            if showControls {
                HStack(spacing: 6) {
                    ForEach(MotionView.allCases) { v in
                        Button(v.label) { withAnimation(.smooth) { theta = v.theta } }
                            .buttonStyle(.bordered)
                            .tint(abs(angle - v.theta) < 1 ? .accentColor : .secondary)
                            .font(.caption)
                    }
                }
            }
        }
    }
}

/// Mapa muscular: boneco de frente e de costas com o músculo principal em vermelho e os auxiliares em rosa.
struct MuscleMapView: View {
    var exercise: Exercise
    var variant: MotionVariant?

    var body: some View {
        if let still = MotionLibrary.body {
            let mu = MotionLibrary.muscles(for: exercise, variant: variant)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    figure(still, "Frente", 90)
                    figure(still, "Costas", -90)
                }
                HStack(spacing: 14) {
                    legend(MotionPalette.hi.color, "Principal: \(names(mu.primary))")
                    if !mu.secondary.isEmpty { legend(MotionPalette.hi2.color, "Auxiliares: \(names(mu.secondary))") }
                }
                .font(.caption)
            }
        }
    }

    private func figure(_ still: ExerciseMotion, _ title: String, _ theta: Double) -> some View {
        MotionStill(motion: still, exercise: exercise, theta: theta, variant: variant)
            .aspectRatio(0.8, contentMode: .fit)
            .clipShape(.rect(cornerRadius: Layout.innerCorner))
            .overlay(alignment: .topLeading) {
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.black.opacity(0.55)).padding(6)
            }
            .frame(maxWidth: .infinity)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func names(_ ids: Set<String>) -> String {
        let order = Muscle.allCases.map(\.rawValue) + ["adutores", "tibial"]
        return ids.sorted { (order.firstIndex(of: $0) ?? 99) < (order.firstIndex(of: $1) ?? 99) }
            .map { Muscle(rawValue: $0)?.label ?? ($0 == "adutores" ? "Adutores" : $0 == "tibial" ? "Tibial anterior" : $0) }
            .joined(separator: ", ")
    }
}
