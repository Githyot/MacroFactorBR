import HeavyFactorCore
import ImageIO
import SwiftUI
import UIKit

/// Animações dos exercícios vindas do ExerciseDB (API gratuita, uso pessoal).
/// Nada fica no repositório: o app busca na hora e guarda só no cache do aparelho.
/// Os endereços das mídias podem mudar, então a escolha automática é refeita a cada 7 dias.
private struct Saved: Codable, Sendable {
    var item: ExerciseDB.Item
    var savedAt: Date
    var manual: Bool
}

@MainActor
enum ExerciseAnimations {
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 200 << 20, directory: nil)
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        cfg.timeoutIntervalForRequest = 20
        return URLSession(configuration: cfg)
    }()

    private static func key(_ exerciseId: String) -> String { "edb.choice.\(exerciseId)" }

    private static func saved(_ exerciseId: String) -> Saved? {
        guard let data = UserDefaults.standard.data(forKey: key(exerciseId)) else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: data)
    }

    private static func save(_ exerciseId: String, _ item: ExerciseDB.Item?, manual: Bool) {
        guard let item else { UserDefaults.standard.removeObject(forKey: key(exerciseId)); return }
        let s = Saved(item: item, savedAt: .now, manual: manual)
        UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: key(exerciseId))
    }

    static func query(for e: Exercise) -> String {
        TrainingLibrary.animationQuery(e.id) ?? e.name
    }

    /// Busca no ExerciseDB.
    static func search(_ query: String) async -> [ExerciseDB.Item] {
        guard let url = ExerciseDB.searchURL(query) else { return [] }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadRevalidatingCacheData
        guard let (data, _) = try? await session.data(for: req) else { return [] }
        return ExerciseDB.decodeSearch(data)
    }

    /// Animação escolhida para o exercício (a da pessoa, se ela trocou; senão a mais parecida com a busca).
    static func item(for e: Exercise, refresh: Bool = false) async -> ExerciseDB.Item? {
        if let s = saved(e.id), !refresh, s.manual || s.savedAt.timeIntervalSinceNow > -7 * 86_400 {
            return s.item
        }
        let manual = saved(e.id)?.manual == true
        let q = manual ? (saved(e.id)?.item.name ?? query(for: e)) : query(for: e)
        let results = await search(q)
        let pick = manual ? (results.first { $0.exerciseId == saved(e.id)?.item.exerciseId } ?? ExerciseDB.best(results, query: q))
                          : ExerciseDB.best(results, query: q)
        if let pick { save(e.id, pick, manual: manual) }
        return pick ?? saved(e.id)?.item
    }

    static func choose(_ item: ExerciseDB.Item, for e: Exercise) { save(e.id, item, manual: true) }

    /// A pessoa escolheu uma animação do ExerciseDB à mão (no lugar da nossa).
    static func hasManualChoice(_ e: Exercise) -> Bool { saved(e.id)?.manual == true }

    static func resetChoice(for e: Exercise) { save(e.id, nil, manual: false) }

    static func gif(_ urlString: String) async -> Data? {
        guard let url = URL(string: urlString), let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
              data.starts(with: Array("GIF".utf8)) else { return nil }
        return data
    }
}

/// Mostra um GIF animado (UIImageView, que anima sozinho e gasta pouco).
struct AnimatedGIF: UIViewRepresentable {
    var data: Data

    func makeUIView(context: Context) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleAspectFit
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        v.setContentHuggingPriority(.defaultLow, for: .vertical)
        v.image = Self.image(data)
        return v
    }

    func updateUIView(_ v: UIImageView, context: Context) {}

    static func image(_ data: Data) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(src)
        guard count > 1 else { return UIImage(data: data) }
        var frames: [UIImage] = []
        var duration = 0.0
        for i in 0..<count {
            guard let cg = CGImageSourceCreateImageAtIndex(src, i, nil) else { continue }
            frames.append(UIImage(cgImage: cg))
            let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let d = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            duration += d < 0.02 ? 0.1 : d
        }
        return UIImage.animatedImage(with: frames, duration: duration)
    }
}

/// Animação do exercício: a nossa (boneco 3D girável) quando existe e a pessoa não trocou pela do ExerciseDB;
/// senão o GIF do ExerciseDB num quadrado branco (enquanto carrega, os 2 quadros antigos).
struct ExerciseAnimationView: View {
    var exercise: Exercise
    var reload: Int = 0

    var body: some View {
        let _ = reload
        if !ExerciseAnimations.hasManualChoice(exercise), let motion = MotionLibrary.motion(exercise.id) {
            MotionPlayer(motion: motion, exercise: exercise)
        } else {
            ExerciseGIFView(exercise: exercise, reload: reload)
        }
    }
}

/// GIF do ExerciseDB num quadrado branco.
struct ExerciseGIFView: View {
    var exercise: Exercise
    var reload: Int = 0
    @State private var data: Data?
    @State private var item: ExerciseDB.Item?
    @State private var loading = true

    var body: some View {
        Color.white
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let data {
                    AnimatedGIF(data: data).padding(8)
                } else if let f = exercise.frames?.first {
                    CachedImage(url: f, side: 340)
                } else if loading {
                    ProgressView()
                } else {
                    Image(systemName: "figure.strengthtraining.traditional").font(.largeTitle).foregroundStyle(.gray)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if loading && data == nil { ProgressView().padding(8) }
            }
            .clipShape(.rect(cornerRadius: Layout.innerCorner))
            .task(id: "\(exercise.id)-\(reload)") { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        guard let it = await ExerciseAnimations.item(for: exercise) else { return }
        if let d = await ExerciseAnimations.gif(it.gifUrl) {
            data = d
        } else if let fresh = await ExerciseAnimations.item(for: exercise, refresh: true),
                  let d = await ExerciseAnimations.gif(fresh.gifUrl) {
            // Endereço antigo deixou de valer: busca de novo.
            data = d
        }
    }
}

/// Lista de animações do ExerciseDB para trocar a escolhida.
struct ExerciseAnimationPicker: View {
    var exercise: Exercise
    var onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [ExerciseDB.Item] = []
    @State private var searching = false

    var body: some View {
        List {
            Section {
                ForEach(results) { r in
                    Button {
                        ExerciseAnimations.choose(r, for: exercise)
                        onChange()
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            PickerThumb(url: r.gifUrl).frame(width: 72, height: 72)
                            Text(r.name.capitalized).font(.subheadline).foregroundStyle(.primary)
                        }
                    }
                }
                if results.isEmpty && !searching {
                    Text("Nada encontrado. Tente outras palavras em inglês (ex.: \"lever chest press\").")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Animações do ExerciseDB (uso pessoal), baixadas na hora.")
            }
            Section {
                Button(MotionLibrary.has(exercise.id) ? "Usar a animação própria do app" : "Voltar para a escolha automática",
                       systemImage: "arrow.uturn.backward") {
                    ExerciseAnimations.resetChoice(for: exercise)
                    onChange()
                    dismiss()
                }
            }
        }
        .overlay { if searching { ProgressView() } }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar em inglês")
        .onSubmit(of: .search) { Task { await run() } }
        .navigationTitle("Trocar animação")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        .task {
            query = ExerciseAnimations.query(for: exercise)
            await run()
        }
    }

    private func run() async {
        searching = true
        results = await ExerciseAnimations.search(query)
        searching = false
    }

    private struct PickerThumb: View {
        var url: String
        @State private var data: Data?
        var body: some View {
            Color.white
                .overlay { if let data { AnimatedGIF(data: data) } else { ProgressView() } }
                .clipShape(.rect(cornerRadius: 8))
                .task(id: url) { data = await ExerciseAnimations.gif(url) }
        }
    }
}
