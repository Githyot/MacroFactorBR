import Foundation

/// Importa as exportações em CSV do Hevy (Configurações › Exportar dados):
/// `workout_data.csv` (treinos série a série) e `measurement_data.csv` (peso, % de gordura e medidas).
public enum HevyImport {
    public struct Result: Sendable {
        public var workouts: [Workout] = []
        public var customExercises: [Exercise] = []
        public var routines: [Routine] = []
        public var measurements: [MeasurementRow] = []
        /// Títulos do Hevy que viraram exercício próprio (sem equivalente na biblioteca).
        public var unmatched: [String] = []
        public init() {}
    }

    public enum Kind { case workouts, measurements, unknown }

    /// Uma linha de medidas do Hevy. `cm` usa as chaves do Hevy sem o sufixo "_cm" (neck, waist, left_bicep…).
    public struct MeasurementRow: Hashable, Sendable {
        public var date: String
        public var weightKg: Double?
        public var fatPercent: Double?
        public var cm: [String: Double] = [:]
    }

    static let measurementKeys = ["neck", "shoulder", "chest", "left_bicep", "right_bicep", "left_forearm", "right_forearm",
                                  "abdomen", "waist", "hips", "left_thigh", "right_thigh", "left_calf", "right_calf"]

    // MARK: CSV

    /// CSV com aspas (vírgulas e quebras de linha dentro de campos), como o Hevy exporta.
    public static func parseCSV(_ text: String) -> [[String: String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var chars = text.makeIterator()
        var pending: Character?
        func next() -> Character? {
            if let p = pending { pending = nil; return p }
            return chars.next()
        }
        while let c = next() {
            if quoted {
                if c == "\"" {
                    if let n = next() {
                        if n == "\"" { field.append("\"") } else { quoted = false; pending = n }
                    } else { quoted = false }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": quoted = true
                case ",": row.append(field); field = ""
                case "\n", "\r\n", "\r":
                    row.append(field); field = ""
                    if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                    row = []
                default: field.append(c)
                }
            }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        guard let header = rows.first?.map({ $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{FEFF}", with: "") }) else { return [] }
        return rows.dropFirst().map { r in
            var d: [String: String] = [:]
            for (i, h) in header.enumerated() where i < r.count { d[h] = r[i] }
            return d
        }
    }

    public static func kind(of text: String) -> Kind {
        let head = String(text.prefix(400))
        if head.contains("exercise_title"), head.contains("set_type") { return .workouts }
        if head.contains("weight_kg"), head.contains("fat_percent") { return .measurements }
        return .unknown
    }

    /// "7 Dec 2026, 19:47" no fuso do aparelho.
    public static func parseDate(_ s: String, timeZone: TimeZone = .current) -> Date? {
        if let iso = ISODate.parse(s.trimmingCharacters(in: .whitespaces)) { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        for format in ["d MMM yyyy, HH:mm", "d MMM yyyy HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ssZ"] {
            f.dateFormat = format
            if let d = f.date(from: s.trimmingCharacters(in: .whitespaces)) { return d }
        }
        return nil
    }

    static func number(_ s: String?) -> Double? {
        guard let s, !s.isEmpty else { return nil }
        return parseDecimal(s)
    }

    /// Id estável (o mesmo treino importado duas vezes não duplica).
    static func stableId(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return "hevy-" + String(h, radix: 36)
    }

    // MARK: Exercícios

    /// Nomes do Hevy → exercícios da biblioteca do app.
    static let exerciseMap: [String: String] = [
        "Calf Extension (Machine)": "panturrilha-leg",
        "Seated Leg Curl (Machine)": "cadeira-flexora",
        "Lying Leg Curl (Machine)": "mesa-flexora",
        "Triceps Rope Pushdown": "triceps-corda",
        "Triceps Pushdown": "triceps-polia",
        "Leg Extension (Machine)": "cadeira-extensora",
        "Lat Pulldown (Cable)": "puxada-frente",
        "Lat Pulldown (Machine)": "puxada-articulada",
        "Single Arm Lat Pulldown": "puxada-unilateral-polia",
        "Incline Chest Press (Machine)": "supino-inclinado-maquina",
        "Chest Press (Machine)": "supino-maquina",
        "Iso-Lateral Chest Press (Machine)": "supino-articulado",
        "Decline Bench Press (Machine)": "supino-declinado-articulado",
        "Chest Press (Band)": "supino-elastico",
        "Dumbbell Row": "remada-unilateral",
        "Iso-Lateral Row (Machine)": "remada-articulada",
        "Seated Row (Machine)": "remada-maquina",
        "Seated Cable Row - V Grip (Cable)": "remada-baixa",
        "Seated Cable Row - Bar Grip": "remada-baixa-aberta",
        "Bent Over Row (Barbell)": "remada-curvada",
        "T Bar Row": "remada-cavalinho",
        "Bicep Curl (Cable)": "rosca-polia",
        "Bicep Curl (Dumbbell)": "rosca-alternada",
        "Bicep Curl (Barbell)": "rosca-direta",
        "EZ Bar Biceps Curl": "rosca-barra-w",
        "Hammer Curl (Dumbbell)": "rosca-martelo",
        "Seated Incline Curl (Dumbbell)": "rosca-inclinada",
        "Concentration Curl": "rosca-concentrada",
        "Spider Curl (Dumbbell)": "rosca-spider",
        "Preacher Curl (Barbell)": "rosca-scott",
        "Preacher Curl (Machine)": "rosca-scott-maquina",
        "Single Arm Lateral Raise (Cable)": "elevacao-lateral-unilateral-polia",
        "Lateral Raise (Dumbbell)": "elevacao-lateral",
        "Lateral Raise (Cable)": "elevacao-lateral-polia",
        "Lateral Raise (Machine)": "elevacao-lateral-maquina",
        "Front Raise (Dumbbell)": "elevacao-frontal",
        "Front Raise (Cable)": "elevacao-frontal-polia",
        "Butterfly (Pec Deck)": "crucifixo-maquina",
        "Chest Fly (Machine)": "crucifixo-maquina",
        "Chest Fly (Dumbbell)": "crucifixo-halter",
        "Cable Fly Crossovers": "crossover",
        "Reverse Fly Single Arm (Cable)": "crucifixo-inverso-polia",
        "Reverse Fly (Machine)": "crucifixo-inverso-maquina",
        "Rear Delt Reverse Fly (Dumbbell)": "crucifixo-inverso",
        "Face Pull": "face-pull",
        "Overhead Triceps Extension (Cable)": "triceps-frances-polia",
        "Triceps Extension (Dumbbell)": "triceps-frances",
        "Skullcrusher (Dumbbell)": "triceps-testa-halter",
        "Skullcrusher (Barbell)": "triceps-testa",
        "Triceps Kickback (Dumbbell)": "triceps-coice",
        "Back Extension (Machine)": "lombar-maquina",
        "Back Extension (Hyperextension)": "hiperextensao",
        "Plank": "prancha",
        "Side Plank": "prancha-lateral",
        "Leg Press (Machine)": "leg-press",
        "Leg Press Horizontal (Machine)": "leg-press-horizontal",
        "Hack Squat (Machine)": "hack",
        "Squat (Barbell)": "agachamento-livre",
        "Squat (Smith Machine)": "agachamento-smith",
        "Goblet Squat": "agachamento-goblet",
        "Bulgarian Split Squat (Dumbbell)": "agachamento-bulgaro",
        "Bulgarian Split Squat": "agachamento-bulgaro",
        "Split Squat (Dumbbell)": "afundo",
        "Lunge (Dumbbell)": "afundo",
        "Straight Leg Deadlift": "stiff",
        "Romanian Deadlift (Barbell)": "terra-romeno",
        "Romanian Deadlift (Dumbbell)": "terra-romeno-halter",
        "Deadlift (Barbell)": "levantamento-terra",
        "Hip Thrust (Barbell)": "elevacao-pelvica",
        "Hip Thrust (Machine)": "elevacao-pelvica-maquina",
        "Hip Abduction (Machine)": "cadeira-abdutora",
        "Hip Adduction (Machine)": "cadeira-adutora",
        "Seated Calf Raise": "panturrilha-sentado",
        "Standing Calf Raise (Machine)": "panturrilha-pe",
        "Shoulder Press (Machine Plates)": "desenvolvimento-articulado",
        "Shoulder Press (Machine)": "desenvolvimento-maquina",
        "Shoulder Press (Dumbbell)": "desenvolvimento-halter",
        "Overhead Press (Barbell)": "desenvolvimento-barra",
        "Arnold Press (Dumbbell)": "desenvolvimento-arnold",
        "Shrug (Dumbbell)": "encolhimento-halter",
        "Shrug (Barbell)": "encolhimento-barra",
        "Bench Press (Barbell)": "supino-reto-barra",
        "Bench Press - Wide Grip (Barbell)": "supino-reto-barra",
        "Bench Press (Dumbbell)": "supino-reto-halter",
        "Bench Press (Smith Machine)": "supino-smith",
        "Incline Bench Press (Barbell)": "supino-inclinado-barra",
        "Incline Bench Press (Dumbbell)": "supino-inclinado-halter",
        "Close Grip Bench Press": "supino-fechado",
        "Pull Up": "barra-fixa",
        "Chin Up": "barra-fixa-supinada",
        "Push Up": "flexao",
        "Triceps Dip": "paralelas-triceps",
        "Chest Dip": "paralelas-peito",
        "Crunch (Machine)": "abdominal-maquina",
        "Crunch": "abdominal-supra",
        "Cable Crunch": "abdominal-polia",
        "Knee Raise Parallel Bars": "elevacao-joelhos-paralela",
        "Leg Raise Parallel Bars": "elevacao-pernas-paralela",
        "Hanging Leg Raise": "elevacao-pernas-barra",
        "Russian Twist (Weighted)": "russian-twist",
        "Air Bike": "bike-air",
        "Running": "corrida",
        "Treadmill": "esteira",
        "Walking": "caminhada",
        "Elliptical Trainer": "eliptico",
        "Recumbent Bike": "bicicleta",
        "Cycling": "bicicleta",
        "Spinning": "spinning",
        "Rowing Machine": "remo-ergometro",
        "Jump Rope": "corda",
        "Stair Machine": "escada",
    ]

    /// Músculo provável pelo nome (para os exercícios que não estão na biblioteca).
    static func guessMuscle(_ title: String) -> Muscle {
        let t = title.lowercased()
        let rules: [(String, Muscle)] = [
            ("calf", .panturrilha), ("leg curl", .posteriores), ("deadlift", .posteriores), ("abduction", .gluteos),
            ("adduction", .gluteos), ("hip thrust", .gluteos), ("glute", .gluteos), ("squat", .quadriceps),
            ("leg press", .quadriceps), ("leg extension", .quadriceps), ("lunge", .quadriceps),
            ("crunch", .abdomen), ("plank", .abdomen), ("scissor", .abdomen), ("leg raise", .abdomen), ("knee raise", .abdomen), ("ab ", .abdomen),
            ("tricep", .triceps), ("pushdown", .triceps), ("skullcrusher", .triceps), ("kickback", .triceps),
            ("curl", .biceps), ("shrug", .trapezio), ("row", .costas), ("pulldown", .costas), ("pull up", .costas), ("chin up", .costas),
            ("back extension", .lombar), ("lateral raise", .ombros), ("front raise", .ombros), ("shoulder", .ombros),
            ("reverse fly", .ombros), ("face pull", .ombros), ("overhead press", .ombros), ("chest", .peito), ("bench", .peito),
            ("fly", .peito), ("push up", .peito), ("dip", .peito), ("run", .cardio), ("walk", .cardio), ("bike", .cardio),
            ("elliptical", .cardio), ("cycling", .cardio), ("rowing", .cardio), ("rope", .cardio), ("stair", .cardio),
        ]
        return rules.first { t.contains($0.0) }?.1 ?? .abdomen
    }

    static func guessEquipment(_ title: String) -> Equipment {
        let t = title.lowercased()
        if t.contains("(machine") || t.contains("iso-lateral") { return .maquina }
        if t.contains("(cable") || t.contains("cable") { return .polia }
        if t.contains("(dumbbell") || t.contains("dumbbell") { return .halter }
        if t.contains("(barbell") || t.contains("barbell") { return .barra }
        if t.contains("ez bar") { return .barra_w }
        if t.contains("(band") { return .elastico }
        if t.contains("smith") { return .smith }
        if t.contains("kettlebell") { return .kettlebell }
        return .peso_corporal
    }

    // MARK: Treinos

    /// - Parameter existing: exercícios que o app já conhece (biblioteca + próprios), para casar nomes.
    public static func workouts(from text: String, existing: [String: Exercise], timeZone: TimeZone = .current) -> Result {
        workouts(fromRows: parseCSV(text), existing: existing, timeZone: timeZone)
    }

    /// Mesmo formato de linha do CSV (uma série por linha); a API é convertida para ele.
    public static func workouts(fromRows rows: [[String: String]], existing: [String: Exercise], timeZone: TimeZone = .current) -> Result {
        var result = Result()
        var custom: [String: Exercise] = [:]
        var order: [String] = []
        var byKey: [String: [[String: String]]] = [:]
        for r in rows {
            guard let title = r["exercise_title"], !title.isEmpty, let start = r["start_time"] else { continue }
            let key = "\(r["title"] ?? "")|\(start)"
            if byKey[key] == nil { order.append(key) }
            byKey[key, default: []].append(r)
        }

        func exerciseId(_ title: String, sets: [[String: String]]) -> String {
            if let id = exerciseMap[title], existing[id] != nil { return id }
            if let e = existing.values.first(where: { $0.name.caseInsensitiveCompare(title) == .orderedSame }) { return e.id }
            let id = stableId("ex|" + title)
            if custom[id] == nil, existing[id] == nil {
                let hasReps = sets.contains { number($0["reps"]) ?? 0 > 0 }
                let hasWeight = sets.contains { number($0["weight_kg"]) ?? 0 > 0 }
                let kind: ExerciseKind = !hasReps ? .duration : hasWeight ? .weight_reps : .bodyweight_reps
                custom[id] = Exercise(id: id, name: title, primary: guessMuscle(title), equipment: guessEquipment(title), kind: kind)
                result.unmatched.append(title)
            }
            return id
        }

        for key in order {
            let rows = byKey[key]!
            let first = rows[0]
            guard let start = parseDate(first["start_time"] ?? "", timeZone: timeZone) else { continue }
            // Id pelo título + minuto de início (UTC): CSV e API do mesmo treino viram o mesmo id.
            let minute = String(ISODate.string(start).prefix(16))
            var w = Workout(id: stableId("\(first["title"] ?? "")|\(minute)"), name: (first["title"] ?? "").isEmpty ? "Treino" : first["title"]!, startedAt: start)
            let end = parseDate(first["end_time"] ?? "", timeZone: timeZone) ?? start.addingTimeInterval(3600)
            w.endedAt = ISODate.string(max(end, start))
            if let d = first["description"], !d.isEmpty { w.notes = d }

            // Um exercício por bloco seguido do mesmo título (o mesmo exercício pode aparecer duas vezes).
            var blocks: [(title: String, rows: [[String: String]])] = []
            for r in rows {
                let t = r["exercise_title"]!
                let idx = Int(r["set_index"] ?? "") ?? 0
                if let last = blocks.last, last.title == t, idx > (Int(last.rows.last?["set_index"] ?? "") ?? -1) {
                    blocks[blocks.count - 1].rows.append(r)
                } else {
                    blocks.append((t, [r]))
                }
            }
            w.exercises = blocks.map { b in
                let sets = b.rows.sorted { (Int($0["set_index"] ?? "") ?? 0) < (Int($1["set_index"] ?? "") ?? 0) }.map { r -> WorkoutSet in
                    let type: SetType = switch r["set_type"] ?? "" {
                    case "warmup": .warmup
                    case "failure": .failure
                    case "dropset", "drop": .drop
                    default: .normal
                    }
                    return WorkoutSet(type: type, weightKg: number(r["weight_kg"]), reps: number(r["reps"]).map { Int($0.rounded()) },
                                      durationSec: number(r["duration_seconds"]).map { Int($0.rounded()) },
                                      distanceKm: number(r["distance_km"]), rpe: number(r["rpe"]), done: true)
                }
                var e = WorkoutExercise(exerciseId: exerciseId(b.title, sets: b.rows), sets: sets, restSec: 90)
                if let ss = b.rows.first?["superset_id"], !ss.isEmpty { e.supersetId = "\(w.id)-ss\(ss)" }
                if let n = b.rows.first?["exercise_notes"], !n.isEmpty { e.notes = n }
                return e
            }
            result.workouts.append(w)
        }
        result.customExercises = Array(custom.values)
        result.routines = routines(from: result.workouts)
        return result
    }

    /// Uma rotina por nome de treino, montada com a vez mais recente (séries e faixa de reps que você fez).
    public static func routines(from workouts: [Workout]) -> [Routine] {
        var latest: [String: Workout] = [:]
        for w in workouts where latest[w.name].map({ $0.startedAt < w.startedAt }) ?? true { latest[w.name] = w }
        return latest.values.sorted { $0.name < $1.name }.map { w in
            var r = Routine(id: stableId("routine|" + w.name), name: w.name, folder: "Hevy")
            r.exercises = w.exercises.map { e in
                let work = e.sets.filter { $0.type != .warmup }
                let reps = work.compactMap(\.reps).filter { $0 > 0 }
                let lo = reps.min() ?? 8, hi = max(reps.max() ?? 12, lo + 1)
                var re = RoutineExercise(exerciseId: e.exerciseId, sets: max(1, work.count), repRange: [lo, hi], restSec: 90)
                re.supersetId = e.supersetId
                return re
            }
            return r
        }
    }

    // MARK: Medidas

    public static func measurements(from text: String, timeZone: TimeZone = .current) -> [MeasurementRow] {
        measurements(fromRows: parseCSV(text), timeZone: timeZone)
    }

    public static func measurements(fromRows rows: [[String: String]], timeZone: TimeZone = .current) -> [MeasurementRow] {
        rows.compactMap { r in
            let raw = r["date"] ?? ""
            let day: String
            if raw.has("^\\d{4}-\\d{2}-\\d{2}$") { day = raw } else if let d = parseDate(raw, timeZone: timeZone) { day = DayKey.from(d) } else { return nil }
            var m = MeasurementRow(date: day, weightKg: number(r["weight_kg"]), fatPercent: number(r["fat_percent"]))
            for k in measurementKeys {
                if let v = number(r["\(k)_cm"]) ?? number(r[k]) { m.cm[k] = v }
            }
            return m
        }
        .sorted { $0.date < $1.date }
    }
}
