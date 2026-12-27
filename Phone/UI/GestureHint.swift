import SwiftUI

/// I gesti disponibili in una certa situazione. `rawValue` dei gesti = frammento delle chiavi `gesture.<nome>`.
enum GestureSet: Equatable {
    case display, trackpad, direct

    init(isControlling: Bool, mode: PointerMode) {
        self = !isControlling ? .display : mode == .trackpad ? .trackpad : .direct
    }

    enum Gesture: String, CaseIterable {
        case move, hold, one, two, tap, pinch

        var symbol: String {
            switch self {
            case .move: "cursorarrow.motionlines"
            case .hold: "hand.draw"
            case .one: "cursorarrow.click"
            case .two: "arrow.up.arrow.down"
            case .tap: "contextualmenu.and.cursorarrow"
            case .pinch: "plus.magnifyingglass"
            }
        }
    }

    var gestures: [Gesture] {
        switch self {
        case .display: [.one, .two, .tap]
        case .trackpad: [.move, .hold, .two, .tap, .pinch]
        case .direct: [.one, .two, .tap, .pinch]
        }
    }
}

/// Promemoria dei gesti, mostrato per qualche secondo quando parte lo streaming o cambia la modalità.
struct GestureHint: View {
    let gestures: [GestureSet.Gesture]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { items }.fixedSize()
            VStack(alignment: .leading, spacing: 10) { items }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .padding(.bottom, 18)
        .allowsHitTesting(false)
    }

    private var items: some View {
        ForEach(gestures, id: \.self) { gesture in
            HStack(spacing: 8) {
                Image(systemName: gesture.symbol).font(.body).foregroundStyle(Theme.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(.key("gesture.\(gesture.rawValue).title")).font(.caption.weight(.semibold))
                    Text(.key("gesture.\(gesture.rawValue).detail")).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct ShowTemporarily: ViewModifier {
    let set: GestureSet?
    @State private var visible: GestureSet?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let visible { GestureHint(gestures: visible.gestures).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .task(id: set) {
                withAnimation(.spring(duration: 0.4)) { visible = set }
                guard set != nil, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
                withAnimation(.easeIn(duration: 0.4)) { visible = nil }
            }
    }
}

extension View {
    /// Mostra il promemoria per 5 secondi ogni volta che `set` cambia; `nil` = niente.
    func gestureHint(_ set: GestureSet?) -> some View { modifier(ShowTemporarily(set: set)) }
}

#Preview(traits: .landscapeLeft) { Color.black.overlay(GestureHint(gestures: GestureSet.trackpad.gestures), alignment: .bottom) }
