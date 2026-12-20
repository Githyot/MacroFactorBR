import HeavyFactorCore
import SwiftUI

@main
struct HeavyFactorApp: App {
    @State private var store = AppStore.shared
    @State private var health = HealthService()
    @State private var backup = BackupService()
    @State private var cloud = CloudSyncService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(health)
                .environment(backup)
                .environment(cloud)
                .task {
                    if ScreenshotMode.isOn { return }
                    store.onChange = { [weak store, weak backup, weak cloud] in
                        guard let store, let backup else { return }
                        backup.scheduleBackup(store)
                        cloud?.schedule(store)
                        ProteinTopUpReminder.reschedule(store)
                    }
                    ProteinTopUpReminder.reschedule(store)
                    health.startObserving(store)
                    await health.sync(into: store)
                }
                // Link de login do conector do Claude (e-mail do Supabase).
                .onOpenURL { url in
                    Task {
                        do { try await cloud.handle(url: url, store: store) } catch { cloud.report(error) }
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    // Ao voltar para o app, busca pesagens novas (balança, Saúde, outro app).
                    // E traz o que o Claude registrou pelo conector.
                    if phase == .active, !ScreenshotMode.isOn {
                        Task {
                            await health.sync(into: store)
                            await cloud.sync(store)
                        }
                    }
                    // Ao sair do app, salva o backup do dia na pasta escolhida.
                    if phase != .active { store.flush() }
                    if phase == .background, store.state.autoBackup {
                        Task { await backup.backupNow(store) }
                    }
                }
        }
    }
}

enum AppTab: Hashable { case dashboard, diary, add, strategy, profile, trainingHome, training, athlete }

struct RootView: View {
    @Environment(AppStore.self) private var store
    @State private var tab: AppTab = ScreenshotMode.tab ?? .dashboard
    @State private var diaryDate = DayKey.today
    @State private var showWorkout = false

    var body: some View {
        if store.profile == nil {
            OnboardingView()
        } else if store.state.appMode == .treino {
            TabView(selection: $tab) {
                Tab("Início", systemImage: "house", value: .trainingHome) { WorkoutHistoryView() }
                Tab("Treino", systemImage: "dumbbell", value: .training) { TrainingHomeView() }
                Tab("Atleta", systemImage: "figure.strengthtraining.traditional", value: .athlete) { AthleteView() }
                Tab("Perfil", systemImage: "person.crop.circle", value: .profile) { ProfileView() }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .modifier(ActiveWorkoutAccessory(show: $showWorkout))
            .onAppear { if ![.trainingHome, .training, .athlete, .profile].contains(tab) { tab = .training } }
        } else {
            TabView(selection: $tab) {
                Tab("Painel", systemImage: "square.grid.2x2", value: .dashboard) {
                    DashboardView(openDiary: { tab = .diary })
                }
                Tab("Diário", systemImage: "book.closed", value: .diary) {
                    DiaryView(date: $diaryDate)
                }
                Tab("Adicionar", systemImage: "plus.circle", value: .add) {
                    AddFoodView(date: diaryDate)
                }
                Tab("Estratégia", systemImage: "target", value: .strategy) {
                    StrategyView()
                }
                Tab("Perfil", systemImage: "person.crop.circle", value: .profile) {
                    ProfileView()
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .modifier(ActiveWorkoutAccessory(show: $showWorkout))
            .onAppear { if ![.dashboard, .diary, .add, .strategy, .profile].contains(tab) { tab = .dashboard } }
        }
    }
}

/// Treino em andamento fica numa barra de vidro acima das abas (como no Hevy), nos dois modos.
struct ActiveWorkoutAccessory: ViewModifier {
    @Environment(AppStore.self) private var store
    @Binding var show: Bool

    func body(content: Content) -> some View {
        Group {
            if let w = store.state.activeWorkout {
                content.tabViewBottomAccessory {
                    Button { show = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "dumbbell.fill").foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(w.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                // Contador do sistema: não redesenha a tela a cada segundo.
                                Text("\(Text(w.startDate, style: .timer)) · \(w.completedSets) séries")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer(minLength: 8)
                            Text("Continuar").font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 14)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                content
            }
        }
        .fullScreenCover(isPresented: $show) { ActiveWorkoutView() }
        // Começou um treino: abre a tela do treino.
        .onChange(of: store.state.activeWorkout?.id) { old, new in
            if new != nil, old != new { show = true }
        }
        // Dynamic Island e tela bloqueada acompanham o treino.
        .onChange(of: store.state.activeWorkout) { _, _ in
            WorkoutLiveActivity.shared.sync(store)
            keepAwake()
        }
        .task {
            WorkoutPrefs.apply()
            WorkoutLiveActivity.shared.sync(store)
            keepAwake()
        }
    }

    /// "Manter a tela ligada no treino".
    private func keepAwake() {
        UIApplication.shared.isIdleTimerDisabled = store.state.activeWorkout != nil
            && WorkoutPrefs.bool(WorkoutPrefs.keepAwake, default: false)
    }
}
