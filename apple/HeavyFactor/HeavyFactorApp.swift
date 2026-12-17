import HeavyFactorCore
import SwiftUI

@main
struct HeavyFactorApp: App {
    @State private var store = AppStore()
    @State private var health = HealthService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(health)
                .task {
                    health.startObserving(store)
                    await health.sync(into: store)
                }
                .onChange(of: scenePhase) { _, phase in
                    // Ao voltar para o app, busca pesagens novas (balança, Saúde, outro app).
                    if phase == .active { Task { await health.sync(into: store) } }
                }
        }
    }
}

enum AppTab: Hashable { case dashboard, diary, add, strategy, profile }

struct RootView: View {
    @Environment(AppStore.self) private var store
    @State private var tab: AppTab = .dashboard
    @State private var diaryDate = DayKey.today

    var body: some View {
        if store.profile == nil {
            OnboardingView()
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
        }
    }
}
