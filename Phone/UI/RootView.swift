import SwiftUI

/// Video a schermo intero; sopra, la schermata iniziale finché non c'è uno stream.
/// Nel controllo remoto la barra sta *sotto* il video; ridotta, lascia al Mac tutto lo schermo.
struct RootView: View {
    let model: ClientModel
    @AppStorage("showsBar") private var showsBar = UIDevice.current.userInterfaceIdiom != .pad
    @State private var isLandscape: Bool?
    @Environment(\.scenePhase) private var phase

    private var hasBar: Bool { model.isControlling && showsBar }

    var body: some View {
        VStack(spacing: 0) {
            ScreenViewRepresentable(player: model.player, pointer: model.pointer, keyboard: model.isControlling ? model.keyboard : nil)
                .gestureHint(model.player.isStreaming ? GestureSet(isControlling: model.isControlling, mode: model.pointer.mode) : nil)
                .overlay(alignment: .topTrailing) { if model.isControlling, model.pointer.isZoomed { zoomOut } }
                .overlay(alignment: .bottomLeading) { if model.isControlling, !showsBar { expand } }
            if hasBar {
                ControlBar(model: model, collapse: { setBar(visible: false) }).transition(.move(edge: .bottom))
            }
        }
        .ignoresSafeArea(.container, edges: hasBar ? .top : .vertical)   // in orizzontale evita solo notch/Dynamic Island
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
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { now in
            guard !model.keyboard.isOnScreen, now != isLandscape else { return }   // la tastiera riduce l'altezza: non è una rotazione
            if isLandscape != nil { model.remote.screenRotated() }
            isLandscape = now
        }
    }

    private var zoomOut: some View {
        BarButton(symbol: "minus.magnifyingglass", label: "action.zoom_out", isOn: true, action: model.pointer.resetZoom)
            .accessibilityIdentifier("bar-zoom")
            .padding(12).padding(.top, 12).transition(.opacity)
    }

    private var expand: some View {
        BarButton(symbol: "chevron.up", label: "action.expand") { setBar(visible: true) }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .opacity(0.6)
            .accessibilityIdentifier("bar-toggle")
            .padding(12).transition(.opacity)
    }

    private func setBar(visible: Bool) {
        if !visible { model.keyboard.isOnScreen = false }
        withAnimation(.easeInOut(duration: 0.2)) { showsBar = visible }
    }
}
