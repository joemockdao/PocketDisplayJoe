import SwiftUI

/// Video a schermo intero; sopra, la schermata iniziale finché non c'è uno stream.
/// Nel controllo remoto la barra sta *sotto* il video, così non copre mai il Mac.
struct RootView: View {
    let model: ClientModel
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            ScreenViewRepresentable(player: model.player, keyboard: model.isControlling ? model.keyboard : nil)
                .gestureHint(whenStreaming: model.player.isStreaming)
            if model.isControlling {
                ControlBar(keyboard: model.keyboard, disconnect: model.disconnect).transition(.move(edge: .bottom))
            }
        }
        .ignoresSafeArea(.container, edges: model.isControlling ? .top : .vertical)   // in orizzontale evita solo notch/Dynamic Island
        .background(.black)
        .overlay { if !model.player.isStreaming { HomeView(model: model).transition(.opacity) } }
        .animation(.easeInOut(duration: 0.35), value: model.player.isStreaming)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            model.refresh()
        }
        .onChange(of: model.macs.all.isEmpty) { model.refresh() }
        .onChange(of: phase) { _, now in if now != .active { model.keyboard.reset() } }
    }
}
