import Foundation

// Registro de treinos no estilo Hevy: séries com carga e repetições, recordes, volume semanal
// por músculo e sugestão de progressão. Mesmo formato JSON do app TypeScript (src/domain/workout).

public enum Muscle: String, Codable, CaseIterable, Sendable {
    case peito, costas, trapezio, lombar, ombros, biceps, triceps, antebraco
    case quadriceps, posteriores, gluteos, panturrilha, abdomen, cardio

    public var label: String {
        switch self {
        case .peito: "Peito"
        case .costas: "Costas"
        case .trapezio: "Trapézio"
        case .lombar: "Lombar"
        case .ombros: "Ombros"
        case .biceps: "Bíceps"
        case .triceps: "Tríceps"
        case .antebraco: "Antebraço"
        case .quadriceps: "Quadríceps"
        case .posteriores: "Posteriores de coxa"
        case .gluteos: "Glúteos"
        case .panturrilha: "Panturrilha"
        case .abdomen: "Abdômen"
        case .cardio: "Cardio"
        }
    }
}

public enum Equipment: String, Codable, CaseIterable, Sendable {
    case barra, barra_w, halter, maquina, articulada, polia, smith, peso_corporal, anilha, kettlebell
    case elastico, caneleira, suspenso, nenhum

    public var label: String {
        switch self {
        case .barra: "Barra"
        case .barra_w: "Barra W"
        case .halter: "Halteres"
        case .maquina: "Máquina"
        case .articulada: "Articulada (Hammer)"
        case .polia: "Polia/cross"
        case .smith: "Smith"
        case .peso_corporal: "Peso corporal"
        case .anilha: "Anilha"
        case .kettlebell: "Kettlebell"
        case .elastico: "Elástico"
        case .caneleira: "Caneleira"
        case .suspenso: "TRX/fita"
        case .nenhum: "Nenhum"
        }
    }
}

/// Como a série é medida: carga × repetições, só repetições, ou tempo.
public enum ExerciseKind: String, Codable, Sendable { case weight_reps, bodyweight_reps, duration }

public struct Exercise: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var primary: Muscle
    public var secondary: [Muscle]
    public var equipment: Equipment
    public var kind: ExerciseKind
    public var custom: Bool?
    /// Dois quadros (início e fim do movimento) do Free Exercise DB, domínio público.
    public var frames: [String]?

    public init(id: String = UUID().uuidString, name: String, primary: Muscle, secondary: [Muscle] = [],
                equipment: Equipment, kind: ExerciseKind = .weight_reps, custom: Bool? = true) {
        self.id = id
        self.name = name
        self.primary = primary
        self.secondary = secondary
        self.equipment = equipment
        self.kind = kind
        self.custom = custom
    }
}

public enum SetType: String, Codable, CaseIterable, Sendable {
    case warmup, normal, failure, drop

    public var label: String {
        switch self {
        case .warmup: "Aquecimento"
        case .normal: "Normal"
        case .failure: "Até a falha"
        case .drop: "Drop set"
        }
    }

    /// Letra mostrada na coluna "Série" (o número aparece nas normais).
    public var badge: String? {
        switch self {
        case .warmup: "A"
        case .failure: "F"
        case .drop: "D"
        case .normal: nil
        }
    }
}

public struct WorkoutSet: Codable, Hashable, Sendable {
    public var type: SetType
    public var weightKg: Double?
    public var reps: Int?
    public var durationSec: Int?
    public var distanceKm: Double?
    /// Esforço percebido, 6 a 10 (10 = falha).
    public var rpe: Double?
    public var done: Bool

    public init(type: SetType = .normal, weightKg: Double? = nil, reps: Int? = nil, durationSec: Int? = nil,
                distanceKm: Double? = nil, rpe: Double? = nil, done: Bool = false) {
        self.type = type
        self.weightKg = weightKg
        self.reps = reps
        self.durationSec = durationSec
        self.distanceKm = distanceKm
        self.rpe = rpe
        self.done = done
    }

    /// Séries de aquecimento não contam para volume nem recordes.
    public var isWorking: Bool { done && type != .warmup }
    public var volume: Double { (weightKg ?? 0) * Double(reps ?? 0) }
}

public struct WorkoutExercise: Codable, Hashable, Identifiable, Sendable {
    public var exerciseId: String
    public var sets: [WorkoutSet]
    public var restSec: Int
    public var notes: String?
    /// Exercícios com o mesmo id de superset são feitos em sequência.
    public var supersetId: String?
    /// Faixa de repetições alvo vinda da rotina (ex.: [8, 12]).
    public var repRange: [Int]?
    /// Só para listas na tela; não vai para o JSON.
    public var uid = UUID().uuidString
    public var id: String { uid }

    enum CodingKeys: String, CodingKey { case exerciseId, sets, restSec, notes, supersetId, repRange }

    public init(exerciseId: String, sets: [WorkoutSet], restSec: Int = 90, supersetId: String? = nil, repRange: [Int]? = nil) {
        self.exerciseId = exerciseId
        self.sets = sets
        self.restSec = restSec
        self.supersetId = supersetId
        self.repRange = repRange
    }

    public var range: (Int, Int) {
        guard let r = repRange, r.count == 2 else { return (8, 12) }
        return (r[0], r[1])
    }
}

public struct Workout: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var routineId: String?
    /// ISO 8601 (UTC), como no app TypeScript.
    public var startedAt: String
    public var endedAt: String?
    public var exercises: [WorkoutExercise]
    public var notes: String?

    public init(id: String = UUID().uuidString, name: String, routineId: String? = nil, startedAt: Date = .now,
                exercises: [WorkoutExercise] = []) {
        self.id = id
        self.name = name
        self.routineId = routineId
        self.startedAt = ISODate.string(startedAt)
        self.exercises = exercises
    }

    public var startDate: Date { ISODate.parse(startedAt) ?? .now }
    public var endDate: Date? { endedAt.flatMap(ISODate.parse) }
    /// Dia local do treino (AAAA-MM-DD).
    public var day: String { DayKey.from(startDate) }

    public var volume: Double { exercises.reduce(0) { $0 + $1.sets.filter(\.isWorking).reduce(0) { $0 + $1.volume } } }
    public var completedSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.isWorking).count } }
    public var reps: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.isWorking).reduce(0) { $0 + ($1.reps ?? 0) } } }

    public func durationMin(now: Date = .now) -> Int {
        max(0, Int(((endDate ?? now).timeIntervalSince(startDate) / 60).rounded()))
    }
}

public struct RoutineExercise: Codable, Hashable, Identifiable, Sendable {
    public var exerciseId: String
    public var sets: Int
    public var repRange: [Int]
    public var restSec: Int
    public var supersetId: String?
    public var uid = UUID().uuidString
    public var id: String { uid }

    enum CodingKeys: String, CodingKey { case exerciseId, sets, repRange, restSec, supersetId }

    public init(exerciseId: String, sets: Int = 3, repRange: [Int] = [8, 12], restSec: Int = 90) {
        self.exerciseId = exerciseId
        self.sets = sets
        self.repRange = repRange
        self.restSec = restSec
    }
}

public struct Routine: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var exercises: [RoutineExercise]
    public var folder: String?
    public var createdAt: String
    /// Aparece no topo da aba Treino.
    public var favorite: Bool?
    /// Some da aba Treino (continua salva; "Mostrar ocultas" traz de volta).
    public var hidden: Bool?
    /// Posição escolhida em "Reordenar rotinas" (sem valor = ordem alfabética, depois das ordenadas).
    public var order: Int?
    /// Fica fora do ciclo da pasta (ex.: Cardio dentro da pasta A1/B1/A2/B2).
    public var outOfCycle: Bool?

    public init(id: String = UUID().uuidString, name: String, exercises: [RoutineExercise] = [], folder: String? = nil) {
        self.id = id
        self.name = name
        self.exercises = exercises
        self.folder = folder
        createdAt = ISODate.string(.now)
    }
}

public struct Program: Codable, Identifiable, Sendable {
    public struct Day: Codable, Sendable {
        public var name: String
        public var exercises: [RoutineExercise]
    }

    public var id: String
    public var name: String
    public var daysPerWeek: Int
    public var level: String
    public var description: String
    public var routines: [Day]

    public var levelLabel: String {
        switch level {
        case "iniciante": "Iniciante"
        case "intermediario": "Intermediário"
        default: "Avançado"
        }
    }
}

/// Datas ISO 8601 com milissegundos, iguais ao `toISOString()` do JavaScript (comparáveis como texto).
public enum ISODate {
    nonisolated(unsafe) private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    nonisolated(unsafe) private static let plain = ISO8601DateFormatter()

    public static func string(_ date: Date) -> String { withFraction.string(from: date) }
    public static func parse(_ s: String) -> Date? { withFraction.date(from: s) ?? plain.date(from: s) }
}

// MARK: - Dados embutidos

public enum TrainingLibrary {
    private static func load<T: Decodable>(_ name: String) -> T? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    public static let exercises: [Exercise] = load("exercises") ?? []
    public static let programs: [Program] = load("programs") ?? []

    public static func search(_ list: [Exercise], query: String, muscle: Muscle? = nil) -> [Exercise] {
        let terms = query.withoutAccents.split(separator: " ").map(String.init)
        return list
            .filter { muscle == nil || $0.primary == muscle || $0.secondary.contains(muscle!) }
            .filter { e in
                let hay = "\(e.name) \(e.primary.label) \(e.equipment.label)".withoutAccents
                return terms.allSatisfy { hay.contains($0) }
            }
            .sorted { a, b in
                if let m = muscle, (a.primary == m) != (b.primary == m) { return a.primary == m }
                return a.name.localizedCompare(b.name) == .orderedAscending
            }
    }
}

// MARK: - Cálculos

public struct PersonalRecords: Equatable, Sendable {
    public var heaviestKg = 0.0
    public var best1RM = 0.0
    public var bestSetVolume = 0.0
    public var mostReps = 0
    public init() {}
}

public struct NewRecord: Hashable, Sendable {
    public enum Kind: String, Sendable { case carga, oneRM = "1RM", volume, repeticoes = "repetições" }
    public var exerciseId: String
    public var kind: Kind
    public var value: Double
    public var previous: Double
}

public struct Suggestion: Equatable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var reason: String
}

public enum TrainingMath {
    /// 1RM estimado (Epley), limitado a 12 repetições.
    public static func estimate1RM(weightKg: Double, reps: Int) -> Double {
        guard weightKg > 0, reps > 0 else { return 0 }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(min(reps, 12)) / 30)
    }

    /// Diz se uma série é plausível para o exercício, comparando com as outras séries dele.
    /// Erros de digitação (ex.: 35 kg × 511 reps, vindos do Hevy) ficam de fora de 1RM e recordes:
    /// reps acima de 3× a mediana (e de 30), ou carga acima de 3× a mediana (e 100 kg a mais).
    public static func plausibility(_ reference: [WorkoutSet]) -> (WorkoutSet) -> Bool {
        func median(_ v: [Double]) -> Double? {
            guard !v.isEmpty else { return nil }
            let s = v.sorted()
            return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        }
        let working = reference.filter(\.isWorking)
        let medR = working.count >= 4 ? median(working.compactMap { $0.reps }.filter { $0 > 0 }.map(Double.init)) : nil
        let medW = working.count >= 4 ? median(working.compactMap { $0.weightKg }.filter { $0 > 0 }) : nil
        return { set in
            let r = Double(set.reps ?? 0), w = set.weightKg ?? 0
            if r > 150 { return false }
            if let medR, r > max(30, 3 * medR) { return false }
            if let medW, w > max(3 * medW, medW + 100) { return false }
            return true
        }
    }

    public static func records(_ sets: [WorkoutSet], base: PersonalRecords = .init(),
                               plausible: (WorkoutSet) -> Bool = { _ in true }) -> PersonalRecords {
        var pr = base
        for s in sets where s.isWorking && plausible(s) {
            let w = s.weightKg ?? 0, r = s.reps ?? 0
            pr.heaviestKg = max(pr.heaviestKg, w)
            pr.best1RM = max(pr.best1RM, estimate1RM(weightKg: w, reps: r))
            pr.bestSetVolume = max(pr.bestSetVolume, w * Double(r))
            pr.mostReps = max(pr.mostReps, r)
        }
        return pr
    }

    public static func personalRecords(_ history: [Workout], exerciseId: String) -> PersonalRecords {
        let sets = history.filter { $0.endedAt != nil }
            .flatMap { $0.exercises.filter { $0.exerciseId == exerciseId }.flatMap(\.sets) }
        return records(sets, plausible: plausibility(sets))
    }

    /// Recordes batidos neste treino em relação ao histórico anterior.
    public static func newRecords(_ workout: Workout, history: [Workout]) -> [NewRecord] {
        let past = history.filter { $0.id != workout.id && $0.startedAt < workout.startedAt }
        var out: [NewRecord] = []
        for e in workout.exercises {
            let before = personalRecords(past, exerciseId: e.exerciseId)
            // Sem histórico não há recorde a bater: o primeiro treino só cria a marca.
            if before.best1RM == 0, before.mostReps == 0 { continue }
            let reference = past.flatMap { $0.exercises.filter { $0.exerciseId == e.exerciseId }.flatMap(\.sets) } + e.sets
            let now = records(e.sets, plausible: plausibility(reference))
            if now.heaviestKg > before.heaviestKg { out.append(.init(exerciseId: e.exerciseId, kind: .carga, value: now.heaviestKg, previous: before.heaviestKg)) }
            if now.best1RM > before.best1RM + 0.05 { out.append(.init(exerciseId: e.exerciseId, kind: .oneRM, value: now.best1RM, previous: before.best1RM)) }
            if now.bestSetVolume > before.bestSetVolume { out.append(.init(exerciseId: e.exerciseId, kind: .volume, value: now.bestSetVolume, previous: before.bestSetVolume)) }
            if now.heaviestKg == 0, now.mostReps > before.mostReps {
                out.append(.init(exerciseId: e.exerciseId, kind: .repeticoes, value: Double(now.mostReps), previous: Double(before.mostReps)))
            }
        }
        return out
    }

    /// Séries da última vez que o exercício foi feito (coluna "Anterior").
    public static func previousSets(_ history: [Workout], exerciseId: String, before: String? = nil) -> [WorkoutSet] {
        let sorted = history.filter { $0.endedAt != nil && (before == nil || $0.startedAt < before!) }
            .sorted { $0.startedAt > $1.startedAt }
        for w in sorted {
            if let e = w.exercises.first(where: { $0.exerciseId == exerciseId && $0.sets.contains(where: \.done) }) {
                return e.sets.filter(\.done)
            }
        }
        return []
    }

    /// Faixa de séries semanais por músculo com melhor evidência para hipertrofia.
    public static let weeklySetsRange = 10...20

    /// Músculos sem meta própria de 10–20 séries: já trabalham nas remadas, no terra e nas pegadas.
    public static let indirectMuscles: Set<Muscle> = [.trapezio, .lombar, .antebraco]

    /// Ordem para as telas de volume: primeiro os músculos com meta, depois os indiretos.
    public static var volumeMuscles: [Muscle] {
        let all = Muscle.allCases.filter { $0 != .cardio }
        return all.filter { !indirectMuscles.contains($0) } + all.filter { indirectMuscles.contains($0) }
    }

    /// Séries efetivas por músculo: o principal conta 1, cada secundário conta meia.
    public static func setsPerMuscle(_ workouts: [Workout], exercises: [String: Exercise], from: String, to: String) -> [Muscle: Double] {
        var out: [Muscle: Double] = [:]
        for w in workouts where w.endedAt != nil && w.day >= from && w.day <= to {
            for e in w.exercises {
                guard let ex = exercises[e.exerciseId], ex.primary != .cardio else { continue }
                let n = Double(e.sets.filter(\.isWorking).count)
                guard n > 0 else { continue }
                out[ex.primary, default: 0] += n
                for m in ex.secondary { out[m, default: 0] += n / 2 }
            }
        }
        return out
    }

    /// Incremento de carga: menor para halteres e polia, 5 kg nas máquinas de placa.
    public static func weightStep(_ ex: Exercise) -> Double {
        switch ex.equipment {
        case .halter, .polia, .caneleira, .elastico: 1
        case .maquina: 5
        default: ex.secondary.count >= 2 ? 2.5 : 2
        }
    }

    /// Progressão dupla: sobe repetições dentro da faixa; com todas no topo (RPE ≤ 9), sobe a carga.
    public static func suggestNext(_ ex: Exercise, last: [WorkoutSet], repRange: (Int, Int) = (8, 12)) -> Suggestion? {
        let work = last.filter { $0.type != .warmup && ($0.weightKg ?? 0) > 0 && ($0.reps ?? 0) > 0 }
        guard !work.isEmpty else { return nil }
        let (lo, hi) = repRange
        let top = work.map { $0.weightKg! }.max()!
        let atTop = work.filter { $0.weightKg == top }
        let minReps = atTop.map { $0.reps! }.min()!
        let hardest = atTop.map { $0.rpe ?? 8 }.max()!
        if minReps >= hi, hardest <= 9 {
            let w = ((top + weightStep(ex)) * 4).rounded() / 4
            return .init(weightKg: w, reps: lo, reason: "Você fez \(hi)+ repetições em todas as séries: suba para \(formatNumber(w, digits: 2)) kg e volte a \(lo) reps.")
        }
        if minReps < lo, hardest >= 10 {
            let w = max(0, ((top - weightStep(ex)) * 4).rounded() / 4)
            return .init(weightKg: w, reps: lo, reason: "Ficou abaixo de \(lo) reps na falha: reduza para \(formatNumber(w, digits: 2)) kg.")
        }
        let target = min(hi, minReps + 1)
        return .init(weightKg: top, reps: target, reason: "Mantenha \(formatNumber(top, digits: 2)) kg e busque \(target) reps em todas as séries.")
    }

    /// Anilhas por lado da barra para chegar à carga.
    public static func platesPerSide(_ targetKg: Double, barKg: Double = 20,
                                     available: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]) -> (plates: [Double], remainderKg: Double) {
        var side = max(0, (targetKg - barKg) / 2)
        var plates: [Double] = []
        for p in available {
            while side + 1e-9 >= p {
                plates.append(p)
                side -= p
            }
        }
        return (plates, (side * 2 * 100).rounded() / 100)
    }

    /// Gasto estimado do treino de musculação (MET ~5).
    public static func estimateKcal(durationMin: Int, bodyWeightKg: Double, met: Double = 5) -> Int {
        Int((met * 3.5 * bodyWeightKg * Double(durationMin) / 200).rounded())
    }

    /// Primeiro dia da semana nas estatísticas (1 = domingo, 2 = segunda). O app ajusta nas configurações do treino.
    nonisolated(unsafe) public static var firstWeekday = 2

    /// Início da semana do dia (segunda, ou domingo se `firstWeekday` = 1).
    public static func weekStart(_ day: String) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let d = DayKey.date(day, calendar: cal)
        let weekday = cal.component(.weekday, from: d) // 1 = domingo
        return DayKey.adding(-((weekday - firstWeekday + 7) % 7), to: day, calendar: cal)
    }

    /// Calculadora de aquecimento (regra do guia): no 1º exercício de cada grupo muscular,
    /// duas séries de aquecimento antes das válidas: ~50% × 10 e ~75% × 5 da carga de trabalho.
    public static func addingWarmups(_ w: Workout, exercises: [String: Exercise]) -> Workout {
        var out = w
        var seen = Set<String>()
        for i in out.exercises.indices {
            guard let ex = exercises[out.exercises[i].exerciseId], ex.kind == .weight_reps,
                  let group = TrainingStats.group(ex.primary) else { continue }
            guard seen.insert(group.rawValue).inserted else { continue }
            guard !out.exercises[i].sets.contains(where: { $0.type == .warmup }),
                  let work = out.exercises[i].sets.compactMap(\.weightKg).max(), work > 0 else { continue }
            let step = weightStep(ex)
            func round(_ v: Double) -> Double { max(step, (v / step).rounded() * step) }
            let warm = [WorkoutSet(type: .warmup, weightKg: round(work * 0.5), reps: 10),
                        WorkoutSet(type: .warmup, weightKg: round(work * 0.75), reps: 5)]
            out.exercises[i].sets.insert(contentsOf: warm, at: 0)
        }
        return out
    }

    /// Semanas seguidas com pelo menos um treino (a semana atual sem treino ainda não quebra).
    public static func weekStreak(_ workouts: [Workout], today: String) -> Int {
        let weeks = Set(workouts.filter { $0.endedAt != nil }.map { weekStart($0.day) })
        var cursor = weekStart(today)
        if !weeks.contains(cursor) { cursor = DayKey.adding(-7, to: cursor) }
        var n = 0
        while weeks.contains(cursor), n < 1000 {
            n += 1
            cursor = DayKey.adding(-7, to: cursor)
        }
        return n
    }

    public struct WeekTotals: Identifiable, Sendable {
        public var weekStart: String
        public var workouts = 0
        public var durationMin = 0
        public var volume = 0.0
        public var sets = 0
        public var id: String { weekStart }
    }

    /// Totais das últimas `weeks` semanas (mais antiga primeiro).
    public static func weeklyTotals(_ list: [Workout], weeks: Int, today: String) -> [WeekTotals] {
        let current = weekStart(today)
        var buckets = (0..<weeks).reversed().map { WeekTotals(weekStart: DayKey.adding(-7 * $0, to: current)) }
        for w in list where w.endedAt != nil {
            if let i = buckets.firstIndex(where: { $0.weekStart == weekStart(w.day) }) {
                buckets[i].workouts += 1
                buckets[i].durationMin += w.durationMin()
                buckets[i].volume += w.volume
                buckets[i].sets += w.completedSets
            }
        }
        return buckets
    }

    /// Monta o treino a partir da rotina, já com as cargas da última vez.
    public static func workout(from routine: Routine, history: [Workout], exercises: [String: Exercise] = [:],
                               now: Date = .now) -> Workout {
        var w = Workout(name: routine.name, routineId: routine.id, startedAt: now)
        w.exercises = routine.exercises.map { re in
            let prev = previousSets(history, exerciseId: re.exerciseId).filter { $0.type != .warmup }
            // Com o exercício conhecido, todas as séries já vêm com a carga da meta (dupla progressão).
            let planned = exercises[re.exerciseId].flatMap { ex -> Double? in
                guard ex.kind == .weight_reps else { return nil }
                let r = re.repRange.count == 2 ? (re.repRange[0], re.repRange[1]) : (8, 12)
                return plan(ex, history: history, setCount: re.sets, repRange: r).weightKg
            }
            let sets = (0..<max(1, re.sets)).map { i in
                WorkoutSet(weightKg: planned ?? (i < prev.count ? prev[i].weightKg : prev.last?.weightKg))
            }
            return WorkoutExercise(exerciseId: re.exerciseId, sets: sets, restSec: re.restSec,
                                   supersetId: re.supersetId, repRange: re.repRange)
        }
        return w
    }
}


/// Ciclo de rotinas: numa pasta em sequência (A1 → B1 → A2 → B2 → A1…), a próxima rotina vem primeiro
/// e a que acabou de ser feita desce para o fim da fila.
public enum RoutineCycle {
    /// Gira `routines` (já na ordem escolhida) para começar pela rotina seguinte à última feita.
    /// Treinos sem `routineId` (importados do Hevy) casam pelo nome.
    public static func rotated(_ routines: [Routine], history: [Workout]) -> [Routine] {
        guard routines.count > 1, let last = lastDoneIndex(routines, history: history) else { return routines }
        let start = (last + 1) % routines.count
        return Array(routines[start...] + routines[..<start])
    }

    static func lastDoneIndex(_ routines: [Routine], history: [Workout]) -> Int? {
        let byId = Dictionary(routines.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        let byName = Dictionary(routines.enumerated().map { ($1.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        for w in history.sorted(by: { $0.startDate > $1.startDate }) {
            if let id = w.routineId, let i = byId[id] { return i }
            if let i = byName[w.name.lowercased()] { return i }
        }
        return nil
    }
}
