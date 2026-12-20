import Foundation

// Animações próprias dos exercícios (geradas por scripts/motions a partir da biomecânica de cada movimento).
// Os pontos do corpo e dos aparelhos vêm em 3D; aqui eles são interpolados no tempo, projetados para o
// ângulo de câmera pedido e transformados numa lista de formas 2D (polígonos, cápsulas e círculos) que a
// tela só precisa pintar. É o mesmo desenho da prévia (scripts/motions/preview/render.js): mudou lá, mude aqui.

public struct ExerciseMotion: Decodable, Sendable {
    /// Ângulo inicial da câmera (0 = de lado, 90 = de frente, −90 = de costas).
    public var cam: Double
    /// Duração de uma repetição completa, em segundos.
    public var dur: Double
    public var names: [String]
    /// Quadros igualmente espaçados em `dur` (10 por segundo; 30 nas marchas): x, y, z de cada nome, em sequência.
    public var frames: [[Double]]
    public var fixed: [String: [Double]]
    public var props: [MotionProp]
    /// Caixa de tudo o que aparece: x0, y0, z0, x1, y1, z1 (cm).
    public var bound: [Double]
    /// Posição e inclinação dos pés (aparelhos e exercícios de perna), por idioma ("pt", "en").
    public var feet: [String: [String]]?
    /// Posições dos pés que a pessoa pode escolher (a primeira é a animação padrão).
    public var variants: [MotionVariant]?

    /// A mesma animação com a posição dos pés escolhida (quadros, aparelho e duração dela).
    public func with(variant key: String?) -> ExerciseMotion {
        guard let key, let v = variants?.first(where: { $0.key == key }) else { return self }
        var m = self
        if let f = v.frames { m.frames = f }
        if let n = v.names { m.names = n }
        if let f = v.fixed { m.fixed = f }
        if let p = v.props { m.props = p }
        if let d = v.dur { m.dur = d }
        return m
    }
}

/// Uma posição dos pés: rótulo e dica por idioma ("pt", "en"), músculos que ela enfatiza e, menos na padrão,
/// os próprios quadros (campos ausentes = iguais aos da animação padrão).
public struct MotionVariant: Decodable, Sendable, Identifiable {
    public var key: String
    public var label: [String: String]
    public var tip: [String: String]?
    public var primary: [String]?
    public var secondary: [String]?
    public var dur: Double?
    public var names: [String]?
    public var frames: [[Double]]?
    public var fixed: [String: [Double]]?
    public var props: [MotionProp]?
    public var id: String { key }
}

public struct MotionProp: Decodable, Sendable {
    public var k: String
    public var z: String?
    public var p: [String]?
    public var r: Double?
    public var c: String?
    public var a: String?
    public var b: String?
    public var t: Double?
    public var w: Double?
    public var at: String?
    public var n: [String]?
    public var hub: Double?
    public var ghost: Bool?
}

public enum MotionLibrary {
    nonisolated(unsafe) private static var cache: [String: ExerciseMotion] = [:]
    private static let lock = NSLock()

    /// Animação própria do exercício (nil se ainda não houver uma).
    public static func motion(_ exerciseId: String) -> ExerciseMotion? {
        lock.lock(); defer { lock.unlock() }
        if let m = cache[exerciseId] { return m }
        guard let url = Bundle.module.url(forResource: "motion-\(exerciseId)", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let m = try? JSONDecoder().decode(ExerciseMotion.self, from: data) else { return nil }
        cache[exerciseId] = m
        return m
    }

    public static func has(_ exerciseId: String) -> Bool { ids.contains(exerciseId) }

    /// Ids dos exercícios que têm animação própria.
    public static let ids: Set<String> = {
        var out: Set<String> = []
        for path in Bundle.module.paths(forResourcesOfType: "json", inDirectory: nil) {
            let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            if name.hasPrefix("motion-") { out.insert(String(name.dropFirst("motion-".count))) }
        }
        return out
    }()

    /// Boneco parado usado no mapa muscular.
    public static var body: ExerciseMotion? { motion("_corpo") }
}

// MARK: - Vetores

public struct V3: Sendable, Equatable {
    public var x, y, z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: V3, k: Double) -> V3 { V3(a.x * k, a.y * k, a.z * k) }
    func dot(_ b: V3) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: V3) -> V3 { V3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var length: Double { (x * x + y * y + z * z).squareRoot() }
    var normalized: V3 { let l = max(length, 1e-9); return V3(x / l, y / l, z / l) }
    func mix(_ b: V3, _ t: Double) -> V3 { V3(x + (b.x - x) * t, y + (b.y - y) * t, z + (b.z - z) * t) }
    /// Parte perpendicular a d (unitário), normalizada.
    func perp(_ d: V3) -> V3 {
        let p = self - d * dot(d)
        return p.length < 1e-6 ? d.cross(V3(0, 0, 1)).normalized : p.normalized
    }
}

public struct P2: Sendable, Equatable {
    public var x, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// Cor RGB (0–1).
public struct MotionColor: Sendable, Equatable {
    public var r, g, b: Double
    public init(_ hex: UInt32) {
        r = Double((hex >> 16) & 255) / 255; g = Double((hex >> 8) & 255) / 255; b = Double(hex & 255) / 255
    }
    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    func shaded(_ k: Double) -> MotionColor { MotionColor(r: min(1, r * k), g: min(1, g * k), b: min(1, b * k)) }
    /// Mistura com outra cor (t = 0 esta, t = 1 a outra).
    func mixed(_ o: MotionColor, _ t: Double) -> MotionColor {
        MotionColor(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }
}

public enum MotionPalette {
    public static let bg = MotionColor(0xF3F4F6), floor = MotionColor(0xE4E7EC), contact = MotionColor(0xB9C0CB)
    static let gap = MotionColor(0x6B7382), gapFar = MotionColor(0x8E95A2)
    static let base = MotionColor(0xDDE1E7), baseFar = MotionColor(0xC3C8D1)
    public static let hi = MotionColor(0xE0312B), hi2 = MotionColor(0xF5ADA5)
    static let hiFar = MotionColor(0xC34A44), hi2Far = MotionColor(0xDDA29B)
    static let steel = MotionColor(0x2B2F36), plateHub = MotionColor(0x9AA1AC)
    static let roles: [String: MotionColor] = [
        "steel": steel, "plate": steel, "pad": MotionColor(0x262A31), "frame": MotionColor(0xAEB5BF),
        "cable": MotionColor(0x59606C), "band": MotionColor(0x3BA55C), "hand": MotionColor(0xC9CED6),
    ]
    static func role(_ name: String?, _ fallback: String) -> MotionColor { roles[name ?? fallback] ?? steel }
}

// MARK: - Formas prontas para pintar

public enum MotionShape: Sendable {
    /// Polígono (suave = curvas pelos pontos médios).
    case poly([P2], fill: MotionColor, stroke: MotionColor?, lineWidth: Double, smooth: Bool, alpha: Double)
    /// Cápsula de a até b com raios ra e rb.
    case capsule(P2, P2, Double, Double, fill: MotionColor)
    case circle(P2, Double, fill: MotionColor, stroke: MotionColor?, lineWidth: Double)
    /// Linhas soltas (gomos do abdômen).
    case lines([(P2, P2)], stroke: MotionColor, lineWidth: Double)
}

/// Resultado de um quadro: formas em coordenadas do desenho (já escaladas para `size`, y para baixo).
public struct MotionFrame: Sendable {
    public var shapes: [MotionShape]
    public var size: Double
}

// MARK: - Músculos

/// Um músculo pintado em volta de um segmento.
struct MusclePatch: Sendable {
    var id: String
    var seg: String
    var u0, u1, angle, halfWidth, bulge: Double
    var abs = false
}

enum Anatomy {
    static let rad: [String: [Double]] = [
        "uarm": [5.8, 5.6, 5.0, 4.6, 4.2], "farm": [4.6, 4.4, 3.8, 3.2, 2.8],
        "thigh": [8.8, 8.2, 7.4, 6.4, 5.6], "shin": [5.6, 5.4, 4.8, 3.8, 3.2],
    ]
    static let ul: [Double] = [0, 0.25, 0.5, 0.75, 1]
    static let torsoU: [Double] = [-0.15, 0, 0.25, 0.5, 0.75, 0.95, 1.08]
    static let torsoA: [Double] = [9, 10, 9.5, 10.5, 12, 11, 7]
    static let torsoL: [Double] = [13, 15, 13.5, 14.5, 17.5, 19, 9]

    static let muscles: [MusclePatch] = [
        .init(id: "peito", seg: "torso", u0: 0.62, u1: 0.97, angle: 36, halfWidth: 36, bulge: 0.12),
        .init(id: "peito", seg: "torso", u0: 0.62, u1: 0.97, angle: -36, halfWidth: 36, bulge: 0.12),
        .init(id: "abdomen", seg: "torso", u0: 0.06, u1: 0.6, angle: 0, halfWidth: 24, bulge: 0.06, abs: true),
        .init(id: "abdomen", seg: "torso", u0: 0.08, u1: 0.58, angle: 64, halfWidth: 20, bulge: 0.04),
        .init(id: "abdomen", seg: "torso", u0: 0.08, u1: 0.58, angle: -64, halfWidth: 20, bulge: 0.04),
        .init(id: "costas", seg: "torso", u0: 0.36, u1: 0.88, angle: 120, halfWidth: 34, bulge: 0.1),
        .init(id: "costas", seg: "torso", u0: 0.36, u1: 0.88, angle: -120, halfWidth: 34, bulge: 0.1),
        .init(id: "lombar", seg: "torso", u0: 0.04, u1: 0.44, angle: 166, halfWidth: 13, bulge: 0.08),
        .init(id: "lombar", seg: "torso", u0: 0.04, u1: 0.44, angle: -166, halfWidth: 13, bulge: 0.08),
        .init(id: "trapezio", seg: "torso", u0: 0.62, u1: 1.1, angle: 180, halfWidth: 40, bulge: 0.08),
        .init(id: "ombros", seg: "uarm", u0: -0.22, u1: 0.44, angle: 90, halfWidth: 95, bulge: 0.18),
        .init(id: "biceps", seg: "uarm", u0: 0.28, u1: 0.96, angle: 0, halfWidth: 50, bulge: 0.16),
        .init(id: "triceps", seg: "uarm", u0: 0.2, u1: 0.97, angle: 180, halfWidth: 62, bulge: 0.12),
        .init(id: "antebraco", seg: "farm", u0: 0, u1: 0.78, angle: 0, halfWidth: 75, bulge: 0.12),
        .init(id: "antebraco", seg: "farm", u0: 0, u1: 0.78, angle: 180, halfWidth: 75, bulge: 0.1),
        .init(id: "quadriceps", seg: "thigh", u0: 0.06, u1: 0.97, angle: 14, halfWidth: 72, bulge: 0.1),
        .init(id: "adutores", seg: "thigh", u0: 0.02, u1: 0.62, angle: -92, halfWidth: 34, bulge: 0.05),
        .init(id: "posteriores", seg: "thigh", u0: 0.14, u1: 0.95, angle: 180, halfWidth: 56, bulge: 0.08),
        .init(id: "panturrilha", seg: "shin", u0: 0.03, u1: 0.66, angle: 150, halfWidth: 36, bulge: 0.24),
        .init(id: "panturrilha", seg: "shin", u0: 0.03, u1: 0.62, angle: -150, halfWidth: 36, bulge: 0.2),
        .init(id: "tibial", seg: "shin", u0: 0.08, u1: 0.86, angle: 40, halfWidth: 30, bulge: 0.06),
    ]
    static let glutes: [MusclePatch] = [
        .init(id: "gluteos", seg: "torso", u0: -0.16, u1: 0.2, angle: 145, halfWidth: 33, bulge: 0.1),
        .init(id: "gluteos", seg: "torso", u0: -0.16, u1: 0.2, angle: -145, halfWidth: 33, bulge: 0.1),
    ]

    static func table(_ xs: [Double], _ ys: [Double], _ x: Double) -> Double {
        if x <= xs[0] { return ys[0] }
        for i in 1..<xs.count where x <= xs[i] {
            return ys[i - 1] + (ys[i] - ys[i - 1]) * (x - xs[i - 1]) / (xs[i] - xs[i - 1])
        }
        return ys[ys.count - 1]
    }
}

// MARK: - Câmera

public struct MotionCamera: Sendable {
    public static let pitch = 10.0
    let right, up, toCam: V3

    public init(theta: Double) {
        let th = theta * .pi / 180, ph = Self.pitch * .pi / 180
        right = V3(cos(th), 0, -sin(th))
        up = V3(-sin(ph) * sin(th), cos(ph), -sin(ph) * cos(th))
        toCam = V3(cos(ph) * sin(th), sin(ph), cos(ph) * cos(th))
    }
    func p(_ q: V3) -> P2 { P2(q.dot(right), q.dot(up)) }
    func depth(_ q: V3) -> Double { q.dot(toCam) }
}

// MARK: - Cena

/// Segmento do corpo como superfície: ponto (u, ângulo) em volta do eixo.
private struct Segment {
    var a: V3, d: V3, len: Double
    /// Eixo curvo (tronco com a coluna enrolada): centro e direção em cada u. Nil = reta de a na direção d.
    var ctr: ((Double) -> V3)? = nil
    var dir: ((Double) -> V3)? = nil
    var front: (Double) -> V3
    /// Lado +90°: nos membros, para fora; no tronco, a direita da pessoa.
    var side: Double?
    var rA: (Double) -> Double
    var rL: (Double) -> Double

    func frame(_ u: Double) -> (V3, V3) {
        let f = front(u), dd = dir?(u) ?? d
        if let side { return (f, dd.cross(f).normalized * side) }
        return (f, f.cross(dd).normalized)
    }
    func surface(_ u: Double, _ angle: Double, _ bulge: Double) -> V3 {
        let k = 1 + bulge, (f, r) = frame(u)
        let ca = cos(angle * .pi / 180), sa = sin(angle * .pi / 180)
        let c = ctr?(u) ?? (a + d * (u * len))
        return c + f * (ca * rA(u) * k) + r * (sa * rL(u) * k)
    }
}

extension ExerciseMotion {
    /// Pontos 3D no instante `time` (segundos), com interpolação entre os quadros.
    public func points(at time: Double) -> [String: V3] {
        let n = frames.count
        guard n > 0 else { return [:] }
        let tt = (time.truncatingRemainder(dividingBy: dur) + dur).truncatingRemainder(dividingBy: dur)
        let x = tt / dur * Double(n)
        let i = Int(x) % n, j = (i + 1) % n, t = x - floor(x)
        var out: [String: V3] = [:]
        out.reserveCapacity(names.count + fixed.count)
        let fa = frames[i], fb = frames[j]
        for (k, name) in names.enumerated() {
            let a = V3(fa[3 * k], fa[3 * k + 1], fa[3 * k + 2]), b = V3(fb[3 * k], fb[3 * k + 1], fb[3 * k + 2])
            out[name] = a.mix(b, t)
        }
        for (k, p) in fixed where p.count == 3 { out[k] = V3(p[0], p[1], p[2]) }
        return out
    }

    /// Formas do quadro, prontas para pintar num quadrado de lado `size` (y para baixo).
    /// primary/secondary: músculos do exercício (ids do Muscle, mais "adutores" e "tibial").
    public func scene(time: Double, theta: Double? = nil, size: Double,
                      primary: Set<String>, secondary: Set<String>) -> MotionFrame {
        let P = points(at: time)
        let cam = MotionCamera(theta: theta ?? cam)
        guard bound.count == 6 else { return MotionFrame(shapes: [], size: size) }
        var sx0 = Double.infinity, sy0 = Double.infinity, sx1 = -Double.infinity, sy1 = -Double.infinity
        for x in [bound[0], bound[3]] { for y in [bound[1], bound[4]] { for z in [bound[2], bound[5]] {
            let q = cam.p(V3(x, y, z))
            sx0 = min(sx0, q.x); sx1 = max(sx1, q.x); sy0 = min(sy0, q.y); sy1 = max(sy1, q.y)
        } } }
        let sc = size * 0.94 / max(sx1 - sx0, sy1 - sy0)
        let mx = (sx0 + sx1) / 2, my = (sy0 + sy1) / 2
        // mundo → tela (y para baixo)
        let toScreen: (P2) -> P2 = { q in P2(size / 2 + (q.x - mx) * sc, size / 2 - (q.y - my) * sc) }
        var b = Builder(cam: cam, map: toScreen, scale: sc, primary: primary, secondary: secondary)

        // piso
        let cx = (bound[0] + bound[3]) / 2, cz = (bound[2] + bound[5]) / 2
        let rx = (bound[3] - bound[0]) / 2, rz = (bound[5] - bound[2]) / 2
        let floor = (0..<40).map { k -> P2 in
            let t = Double(k) / 40 * 2 * .pi
            return toScreen(cam.p(V3(cx + cos(t) * rx, 0, cz + sin(t) * rz)))
        }
        var shapes: [MotionShape] = [.poly(floor, fill: MotionPalette.floor, stroke: nil, lineWidth: 0, smooth: false, alpha: 1)]
        // pontos de apoio no chão (pé, joelho, mão, cotovelo): marca escura sob o que encosta no piso
        for k in ["he", "ba", "to", "kn", "ha", "el"] { for sd in ["R", "L"] {
            guard let q = P[k + sd], q.y <= 8 else { continue }
            let ring = (0..<16).map { i -> P2 in
                let t = Double(i) / 16 * 2 * .pi
                return toScreen(cam.p(V3(q.x + cos(t) * 4.5, 0, q.z + sin(t) * 4.5)))
            }
            shapes.append(.poly(ring, fill: MotionPalette.contact, stroke: nil, lineWidth: 0, smooth: false,
                                alpha: min(1, max(0, (8 - q.y) / 3))))
        } }
        let center = b.body(P)
        b.props(props, P, center)
        for piece in b.pieces.enumerated().sorted(by: { ($0.element.z, $0.offset) < ($1.element.z, $1.offset) }) {
            shapes += piece.element.shapes
        }
        return MotionFrame(shapes: shapes, size: size)
    }
}

private struct Piece {
    var z: Double
    var shapes: [MotionShape]
}

private struct Builder {
    let cam: MotionCamera
    let map: (P2) -> P2
    let scale: Double
    let primary: Set<String>
    let secondary: Set<String>
    var pieces: [Piece] = []
    var center = 0.0

    init(cam: MotionCamera, map: @escaping (P2) -> P2, scale: Double, primary: Set<String>, secondary: Set<String>) {
        self.cam = cam; self.map = map; self.scale = scale; self.primary = primary; self.secondary = secondary
    }

    func s(_ q: V3) -> P2 { map(cam.p(q)) }

    /// far: 0 = perto, 1 = longe (rampa, para a cor não piscar quando o membro cruza o meio do corpo).
    func tone(_ id: String, _ far: Double) -> MotionColor {
        if primary.contains(id) { return MotionPalette.hi.mixed(MotionPalette.hiFar, far) }
        if secondary.contains(id) { return MotionPalette.hi2.mixed(MotionPalette.hi2Far, far) }
        return MotionPalette.base.mixed(MotionPalette.baseFar, far)
    }

    func capsule(_ a: V3, _ b: V3, _ ra: Double, _ rb: Double, _ fill: MotionColor) -> MotionShape {
        .capsule(s(a), s(b), ra * scale, rb * scale, fill: fill)
    }

    func patch(_ S: Segment, _ m: MusclePatch, far: Double, gap: MotionColor) -> [MotionShape] {
        guard m.halfWidth > 0 else { return [] }
        let um = (m.u0 + m.u1) / 2
        let (f, r) = S.frame(um)
        let beta = atan2(r.dot(cam.toCam) / S.rL(um), f.dot(cam.toCam) / S.rA(um)) * 180 / .pi
        var d = m.angle - beta
        d = (d + 540).truncatingRemainder(dividingBy: 360) - 180
        let n = 8
        var left: [P2] = [], right: [P2] = []
        var widest = 0.0
        for i in 0...n {
            let t = Double(i) / Double(n), u = m.u0 + (m.u1 - m.u0) * t
            let half = m.halfWidth * pow(sin(.pi * t), 0.5)
            var lo = max(d - half, -88), hi = min(d + half, 88)
            if lo > hi { lo = d > 0 ? 88 : -88; hi = lo } else { widest = max(widest, hi - lo) }
            // estufado some perto da borda da silhueta, para o músculo não "vazar" do contorno
            let bul = m.bulge * sin(.pi * t) * max(0, cos((lo + hi) / 2 * .pi / 180))
            left.append(s(S.surface(u, beta + lo, bul)))
            right.append(s(S.surface(u, beta + hi, bul)))
        }
        // perto da borda o músculo some aos poucos (antes sumia de uma vez e piscava)
        let alpha = min(1, max(0, (widest - 4) / 16))
        guard alpha > 0 else { return [] }
        var out: [MotionShape] = [.poly(left + right.reversed(), fill: tone(m.id, far), stroke: gap, lineWidth: 0.7 * scale, smooth: true, alpha: alpha)]
        if m.abs && alpha > 0.5 {
            var ls: [(P2, P2)] = []
            for u in [0.2, 0.33, 0.46] {
                let lo = max(d - m.halfWidth * 0.85, -86), hi = min(d + m.halfWidth * 0.85, 86)
                if hi > lo { ls.append((s(S.surface(u, beta + lo, m.bulge)), s(S.surface(u, beta + hi, m.bulge)))) }
            }
            if abs(d) < 86 { ls.append((s(S.surface(0.08, beta + d, m.bulge)), s(S.surface(0.58, beta + d, m.bulge)))) }
            out.append(.lines(ls, stroke: gap, lineWidth: 0.8 * scale))
        }
        return out
    }

    mutating func body(_ P: [String: V3]) -> Double {
        func pt(_ k: String) -> V3 { P[k] ?? V3(0, 0, 0) }
        center = cam.depth(pt("hip")) * 0.5 + cam.depth(pt("sh")) * 0.5
        let farT: (Double) -> Double = { [center] z in min(1, max(0, (center - 3 - z) / 8)) }
        let gapAt: (Double) -> MotionColor = { MotionPalette.gap.mixed(MotionPalette.gapFar, $0) }
        let baseAt: (Double) -> MotionColor = { MotionPalette.base.mixed(MotionPalette.baseFar, $0) }

        func limb(_ name: String, _ a: V3, _ b: V3, _ mk: String, _ side: Double) {
            let d = (b - a).normalized, len = (b - a).length, f = (pt(mk) - a).perp(d)
            let rad = Anatomy.rad[name] ?? [5, 5, 5, 5, 5]
            let rr: (Double) -> Double = { u in Anatomy.table(Anatomy.ul, rad, u) }
            let seg = Segment(a: a, d: d, len: len, front: { _ in f }, side: side, rA: rr, rL: rr)
            let z = cam.depth(a.mix(b, 0.5)), far = farT(z), gap = gapAt(far)
            var shapes = [capsule(a, b, rr(0), rr(1), gap)]
            for m in Anatomy.muscles where m.seg == name {
                shapes += patch(seg, m, far: far, gap: gap)
            }
            pieces.append(Piece(z: z, shapes: shapes))
        }
        for (sd, side) in [("R", 1.0), ("L", -1.0)] {
            limb("uarm", pt("sh" + sd), pt("el" + sd), "au" + sd, side)
            limb("farm", pt("el" + sd), pt("ha" + sd), "af" + sd, side)
            limb("thigh", pt("hp" + sd), pt("kn" + sd), "at" + sd, side)
            limb("shin", pt("kn" + sd), pt("an" + sd), "as" + sd, side)
            let ha = pt("ha" + sd), hz = cam.depth(ha), hf = farT(hz)
            pieces.append(Piece(z: hz + 0.5, shapes: [.circle(s(ha), 4.3 * scale, fill: baseAt(hf), stroke: gapAt(hf), lineWidth: 1.4 * scale)]))
            let he = pt("he" + sd), to = pt("to" + sd), an = pt("an" + sd), ba = P["ba" + sd] ?? he.mix(to, 0.68)
            let fz = cam.depth(he.mix(to, 0.5)), ff = farT(fz), g = gapAt(ff)
            var foot = [capsule(an, he.mix(ba, 0.4), 3.4, 3.6, g), capsule(he, ba, 3.6, 3.1, g), capsule(ba, to, 2.8, 2.3, g)]
            // articulações do pé: calcanhar, bola do pé e ponta (ficam claras para ver onde o pé apoia)
            for (q, r) in [(he, 2.0), (ba, 1.9), (to, 1.5)] {
                foot.append(.circle(s(q), r * scale, fill: baseAt(ff), stroke: nil, lineWidth: 0))
            }
            pieces.append(Piece(z: fz, shapes: foot))
        }
        // tronco
        let hip = pt("hip"), sh = pt("sh"), T = (sh - hip).normalized, len = (sh - hip).length
        // coluna curva (abdominal): o eixo do tronco passa pela lombar ("lo") no meio
        let lo = P["lo"] ?? hip.mix(sh, 0.5), q = lo * 2 - hip.mix(sh, 0.5)
        let ctr: (Double) -> V3 = { u in hip * ((1 - u) * (1 - u)) + q * (2 * u * (1 - u)) + sh * (u * u) }
        let dir: (Double) -> V3 = { u in ((q - hip) * (2 * (1 - u)) + (sh - q) * (2 * u)).normalized }
        let fh = (pt("aT") - hip).perp(dir(0)), fs = (pt("aS") - sh).perp(dir(1))
        let seg = Segment(a: hip, d: T, len: len, ctr: ctr, dir: dir,
                          front: { u in fh.mix(fs, min(1, max(0, u))).perp(dir(u)) }, side: nil,
                          rA: { u in Anatomy.table(Anatomy.torsoU, Anatomy.torsoA, u) },
                          rL: { u in Anatomy.table(Anatomy.torsoU, Anatomy.torsoL, u) })
        let tz = center - 3
        var torso: [MotionShape] = [capsule(sh, pt("neck"), 5, 4.6, MotionPalette.gap)]
        // silhueta única: envoltória convexa das fatias (fatias soltas deixavam frestas vistas de lado)
        var ring: [P2] = []
        var u = -0.15
        while u <= 1.081 {
            ring += stride(from: 0.0, to: 360, by: 15).map { a in s(seg.surface(u, a, 0.02)) }
            u += 0.0825
        }
        torso.append(.poly(convexHull(ring), fill: MotionPalette.gap, stroke: nil, lineWidth: 0, smooth: false, alpha: 1))
        for m in Anatomy.muscles where m.seg == "torso" { torso += patch(seg, m, far: 0, gap: MotionPalette.gap) }
        pieces.append(Piece(z: tz, shapes: torso))
        let gz = cam.depth(hip + fh * -9)
        pieces.append(Piece(z: max(gz, tz + 0.1), shapes: Anatomy.glutes.flatMap { patch(seg, $0, far: 0, gap: MotionPalette.gap) }))
        let head = pt("head")
        pieces.append(Piece(z: max(cam.depth(head), tz + 0.2),
                            shapes: [.circle(s(head), 10.6 * scale, fill: MotionPalette.base, stroke: MotionPalette.gap, lineWidth: 1.6 * scale)]))
        return center
    }

    mutating func props(_ props: [MotionProp], _ P: [String: V3], _ center: Double) {
        func at(_ k: String?) -> V3 { k.flatMap { P[$0] } ?? V3(0, 0, 0) }
        for p in props {
            let zfix: Double? = p.z == "back" ? -1e6 : p.z == "front" ? 1e6 : nil
            switch p.k {
            case "tube":
                let list = p.p ?? []
                guard list.count > 1 else { continue }
                for i in 0..<(list.count - 1) {
                    let a = at(list[i]), b = at(list[i + 1])
                    pieces.append(Piece(z: zfix ?? cam.depth(a.mix(b, 0.5)),
                                        shapes: [capsule(a, b, p.r ?? 2, p.r ?? 2, MotionPalette.role(p.c, "frame"))]))
                }
            case "slab":
                let a = at(p.a), b = at(p.b), ax = (b - a).normalized, Z = V3(0, 0, 1), tn = ax.cross(Z).normalized
                let h = (p.t ?? 7) / 2, w = (p.w ?? 30) / 2
                func corner(_ e: V3, _ s1: Double, _ q: Double) -> V3 { e + tn * (s1 * h) + Z * (q * w) }
                let C = [corner(a, -1, -1), corner(a, 1, -1), corner(a, 1, 1), corner(a, -1, 1),
                         corner(b, -1, -1), corner(b, 1, -1), corner(b, 1, 1), corner(b, -1, 1)]
                let faces: [([Int], V3)] = [([0, 1, 2, 3], ax * -1), ([4, 5, 6, 7], ax), ([1, 5, 6, 2], tn),
                                            ([0, 4, 7, 3], tn * -1), ([2, 6, 7, 3], Z), ([0, 4, 5, 1], Z * -1)]
                let base = MotionPalette.role(p.c, "pad")
                var shapes: [MotionShape] = []
                for (ix, n) in faces {
                    let k = n.dot(cam.toCam)
                    guard k > 0 else { continue }
                    let shade = 0.78 + 0.22 * max(0, n.y) + 0.1 * k
                    shapes.append(.poly(ix.map { s(C[$0]) }, fill: base.shaded(shade), stroke: nil, lineWidth: 0, smooth: false, alpha: 1))
                }
                pieces.append(Piece(z: zfix ?? cam.depth(a.mix(b, 0.5)), shapes: shapes))
            case "disc":
                let c = at(p.at)
                let n = p.n.map { (at($0[1]) - at($0[0])).normalized } ?? V3(0, 0, 1)
                let e1 = V3(0, 1, 0).perp(n), e2 = n.cross(e1)
                let r = p.r ?? 6
                func ring(_ o: V3, _ rr: Double) -> [P2] {
                    (0..<24).map { k in let t = Double(k) / 24 * 2 * .pi; return s(o + e1 * (cos(t) * rr) + e2 * (sin(t) * rr)) }
                }
                let z = zfix ?? cam.depth(c)
                let alpha = (p.ghost ?? false) ? 1 - 0.68 * min(1, max(0, (z - center - 8) / 8)) : 1
                let sgn: Double = n.dot(cam.toCam) > 0 ? 1 : -1, th = r > 10 ? 2.2 : 1.2
                let col = MotionPalette.role(p.c, "plate")
                var shapes: [MotionShape] = [
                    .poly(ring(c + n * (-sgn * th), r), fill: col.shaded(0.75), stroke: nil, lineWidth: 0, smooth: false, alpha: alpha),
                    .poly(ring(c + n * (sgn * th), r), fill: col, stroke: nil, lineWidth: 0, smooth: false, alpha: alpha),
                ]
                if let hub = p.hub {
                    shapes.append(.poly(ring(c + n * (sgn * th), hub), fill: MotionPalette.plateHub, stroke: nil, lineWidth: 0, smooth: false, alpha: alpha))
                }
                pieces.append(Piece(z: z, shapes: shapes))
            case "ball":
                let c = at(p.at)
                pieces.append(Piece(z: zfix ?? cam.depth(c), shapes: [.circle(s(c), (p.r ?? 6) * scale, fill: MotionPalette.role(p.c, "pad"), stroke: nil, lineWidth: 0)]))
            default:
                continue
            }
        }
    }
}

// MARK: - Músculos de cada exercício

extension MotionLibrary {
    /// Músculos que o boneco pinta: principal (vermelho forte) e auxiliares (rosa).
    /// Adutora e tibial não têm grupo próprio na biblioteca; aqui eles ganham o desenho certo.
    /// Músculos da posição dos pés escolhida (ou os do exercício, se ela não muda nada).
    public static func muscles(for e: Exercise, variant: MotionVariant?) -> (primary: Set<String>, secondary: Set<String>) {
        var mu = muscles(for: e)
        if let p = variant?.primary { mu.primary = Set(p) }
        if let s = variant?.secondary { mu.secondary = Set(s) }
        mu.secondary.subtract(mu.primary)
        return mu
    }

    public static func muscles(for e: Exercise) -> (primary: Set<String>, secondary: Set<String>) {
        var primary: Set<String> = [e.primary.rawValue]
        var secondary = Set(e.secondary.map(\.rawValue))
        if e.id.contains("adutora") || e.id.contains("adutor") {
            primary = ["adutores"]; secondary.insert("gluteos")
        } else if e.id.contains("tibial") {
            primary = ["tibial"]
        }
        secondary.subtract(primary)
        return (primary, secondary)
    }
}

/// Envoltória convexa (cadeia monótona) dos pontos da tela.
func convexHull(_ pts: [P2]) -> [P2] {
    let p = pts.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
    guard p.count > 2 else { return p }
    func cr(_ o: P2, _ a: P2, _ b: P2) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
    var lo: [P2] = [], up: [P2] = []
    for q in p {
        while lo.count >= 2 && cr(lo[lo.count - 2], lo[lo.count - 1], q) <= 0 { lo.removeLast() }
        lo.append(q)
    }
    for q in p.reversed() {
        while up.count >= 2 && cr(up[up.count - 2], up[up.count - 1], q) <= 0 { up.removeLast() }
        up.append(q)
    }
    return Array(lo.dropLast() + up.dropLast())
}
