import HeavyFactorCore
import SwiftUI

/// Escolha de exercícios: busca, filtro por músculo (chips de vidro) e seleção múltipla.
struct ExercisePickerView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onPick: ([String]) -> Void

    @State private var query = ""
    @State private var muscle: Muscle?
    @State private var selected: [String] = []
    @State private var creating = false

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 6) {
                        HStack(spacing: 6) {
                            chip("Todos", nil)
                            ForEach(Muscle.allCases, id: \.self) { chip($0.label, $0) }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                ForEach(TrainingLibrary.search(store.allExercises, query: query, muscle: muscle)) { e in
                    Button {
                        if let i = selected.firstIndex(of: e.id) { selected.remove(at: i) } else { selected.append(e.id) }
                    } label: {
                        HStack(spacing: 12) {
                            ExerciseThumb(exercise: e, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).fitting(2, scale: 0.85)
                                Text("\(e.primary.label) · \(e.equipment.label)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if let i = selected.firstIndex(of: e.id) {
                                Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                                    .frame(width: 24, height: 24).background(Circle().fill(Color.accentColor))
                            }
                        }
                    }
                    .tint(.primary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $query, prompt: "Buscar exercício")
        .navigationTitle("Exercícios")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(selected.isEmpty ? "Adicionar" : "Adicionar (\(selected.count))", systemImage: "checkmark") {
                    onPick(selected)
                    dismiss()
                }
                .disabled(selected.isEmpty)
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Criar exercício", systemImage: "plus") { creating = true }
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { CustomExerciseForm { selected.append($0.id) } }
        }
    }

    private func chip(_ title: String, _ m: Muscle?) -> some View {
        Button(title) { withAnimation(.smooth) { muscle = m } }
            .font(.subheadline)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .buttonStyle(.plain)
            .glassEffect(muscle == m ? .regular.tint(Color.accentColor.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)
    }
}

struct CustomExerciseForm: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onCreate: (Exercise) -> Void
    @State private var e = Exercise(name: "", primary: .peito, equipment: .halter)

    var body: some View {
        Form {
            TextField("Nome", text: $e.name)
            Picker("Músculo principal", selection: $e.primary) {
                ForEach(Muscle.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("Equipamento", selection: $e.equipment) {
                ForEach(Equipment.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("Medida", selection: $e.kind) {
                Text("Carga × repetições").tag(ExerciseKind.weight_reps)
                Text("Só repetições").tag(ExerciseKind.bodyweight_reps)
                Text("Tempo").tag(ExerciseKind.duration)
            }
        }
        .navigationTitle("Novo exercício")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Salvar", systemImage: "checkmark") {
                    store.addCustomExercise(e)
                    onCreate(e)
                    dismiss()
                }
                .disabled(e.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}

/// Miniatura: o nosso boneco quando há animação própria; senão alterna os 2 quadros do Free Exercise DB.
struct ExerciseThumb: View {
    var exercise: Exercise
    var size: CGFloat
    var animated = false

    var body: some View {
        Group {
            if let motion = MotionLibrary.motion(exercise.id) {
                if animated {
                    MotionPlayer(motion: motion, exercise: exercise, showControls: false)
                } else {
                    MotionStill(motion: motion, exercise: exercise, time: motion.dur * 0.35)
                }
            } else if let frames = exercise.frames, frames.count == 2 {
                if animated {
                    TimelineView(.periodic(from: .now, by: 0.8)) { ctx in
                        let i = Int(ctx.date.timeIntervalSinceReferenceDate / 0.8) % 2
                        CachedImage(url: frames[i], side: size)
                    }
                } else {
                    CachedImage(url: frames[0], side: size)
                }
            } else {
                Image(systemName: "dumbbell").foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(Color.white)
        .clipShape(.rect(cornerRadius: size * 0.22))
    }
}

/// Imagem da internet reduzida ao tamanho da miniatura e guardada na memória e no disco
/// (o AsyncImage baixava de novo a cada vez que a linha voltava para a tela).
struct CachedImage: View {
    var url: String
    var side: CGFloat
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "dumbbell").foregroundStyle(.secondary)
            }
        }
        .task(id: url) {
            image = ThumbCache.shared.cached(url)
            if image == nil { image = await ThumbCache.shared.load(url, side: side) }
        }
    }
}

final class ThumbCache: @unchecked Sendable {
    static let shared = ThumbCache()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 150 << 20)
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()

    init() { memory.countLimit = 400 }

    func cached(_ url: String) -> UIImage? { memory.object(forKey: url as NSString) }

    func load(_ url: String, side: CGFloat) async -> UIImage? {
        guard let u = URL(string: url), let (data, _) = try? await session.data(from: u) else { return nil }
        let px = side * 3
        let img = await Task.detached(priority: .utility) { () -> UIImage? in
            guard let full = UIImage(data: data) else { return nil }
            return full.preparingThumbnail(of: CGSize(width: px, height: px * full.size.height / max(full.size.width, 1))) ?? full
        }.value
        if let img { memory.setObject(img, forKey: url as NSString) }
        return img
    }
}
