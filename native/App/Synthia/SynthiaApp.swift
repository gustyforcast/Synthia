import SwiftUI

@main
struct SynthiaApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase

    private var finish: Finish {
        switch model.finishChoice {
        case .graphite: .graphite
        case .aluminium: .aluminium
        case .auto: scheme == .dark ? .graphite : .aluminium
        }
    }

    var body: some View {
        PlayView()
            .environment(\.finish, finish)
            .preferredColorScheme(model.finishChoice == .auto ? nil : (finish.isDark ? .dark : .light))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .fullScreenCover(isPresented: Binding(get: { model.bashActive }, set: { if !$0 { model.exitBash() } })) {
                BashView()
                    .environment(model)
                    .environment(\.finish, finish)
            }
            .onChange(of: phase) { _, p in
                if p == .active && !model.audioRunning { model.startAudio() }
            }
    }
}
