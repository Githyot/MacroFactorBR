import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct ExerciseMotionTests {
    @Test func carregaAnimacaoEMontaCena() throws {
        let m = try #require(MotionLibrary.motion("supino-reto-barra"))
        #expect(m.dur > 1)
        #expect(m.names.contains("hip"))
        for theta in [0.0, 35, 90, -90] {
            let f = m.scene(time: 0.7, theta: theta, size: 300, primary: ["peito"], secondary: ["triceps", "ombros"])
            #expect(f.shapes.count > 40)
            for shape in f.shapes {
                switch shape {
                case .poly(let pts, _, _, _, _, _):
                    #expect(pts.allSatisfy { $0.x.isFinite && $0.y.isFinite })
                case .capsule(let a, let b, let ra, let rb, _):
                    #expect(a.x.isFinite && b.y.isFinite && ra.isFinite && rb.isFinite)
                case .circle(let c, let r, _, _, _):
                    #expect(c.x.isFinite && r > 0)
                case .lines(let ls, _, _):
                    #expect(ls.allSatisfy { $0.0.x.isFinite && $0.1.y.isFinite })
                }
            }
        }
    }

    @Test func musculoPrincipalApareceEmVermelho() throws {
        let m = try #require(MotionLibrary.motion("elevacao-lateral"))
        let f = m.scene(time: 1, theta: 90, size: 300, primary: ["ombros"], secondary: [])
        let red = f.shapes.contains { if case .poly(_, let fill, _, _, _, _) = $0 { return fill == MotionPalette.hi }; return false }
        #expect(red)
    }

    @Test func interpolaEntreQuadros() throws {
        let m = try #require(MotionLibrary.motion("rosca-direta"))
        let a = m.points(at: 0), b = m.points(at: m.dur / 2)
        let ha = try #require(a["haR"]), hb = try #require(b["haR"])
        #expect((ha - hb).length > 10)
        // volta ao início no fim do ciclo
        let c = try #require(m.points(at: m.dur)["haR"])
        #expect((ha - c).length < 0.5)
    }

    @Test func legPressTrazPosicaoDosPes() throws {
        let m = try #require(MotionLibrary.motion("leg-press"))
        #expect(m.feet?["pt"]?.isEmpty == false)
        #expect(m.feet?["en"]?.count == m.feet?["pt"]?.count)
        #expect(MotionLibrary.motion("rosca-direta")?.feet == nil)
    }

    @Test func posicaoDosPesTrocaQuadrosEMusculos() throws {
        let m = try #require(MotionLibrary.motion("leg-press"))
        let vs = try #require(m.variants)
        #expect(vs.first?.key == "padrao" && vs.first?.frames == nil)
        let altos = try #require(vs.first { $0.key == "altos" })
        #expect(altos.label["pt"] == "Pés altos" && altos.label["en"] != nil && altos.tip?["pt"]?.isEmpty == false)
        let v = m.with(variant: "altos")
        #expect(v.frames != m.frames && v.names == m.names)
        #expect(m.with(variant: nil).frames == m.frames && m.with(variant: "nao-existe").frames == m.frames)
        // a variação desenha sem erro e pinta os músculos dela
        let s = v.scene(time: v.dur / 2, theta: 0, size: 300, primary: ["gluteos"], secondary: [])
        #expect(!s.shapes.isEmpty)
        let ex = try #require(TrainingLibrary.exercises.first { $0.id == "leg-press" })
        let mu = MotionLibrary.muscles(for: ex, variant: altos)
        #expect(mu.primary.contains("gluteos") && !mu.secondary.contains("gluteos"))
        #expect(MotionLibrary.muscles(for: ex, variant: vs.first).primary == MotionLibrary.muscles(for: ex).primary)
        #expect(MotionLibrary.motion("rosca-direta")?.variants == nil)
    }

    @Test func todasAsAnimacoesSaoDeExerciciosDaBiblioteca() {
        let ids = Set(TrainingLibrary.exercises.map(\.id))
        let motions = MotionLibrary.ids
        #expect(!motions.isEmpty)
        for id in motions where !id.hasPrefix("_") { #expect(ids.contains(id), "\(id)") }
        #expect(MotionLibrary.body != nil)
    }
}
