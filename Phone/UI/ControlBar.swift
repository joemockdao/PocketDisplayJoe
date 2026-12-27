import SwiftUI

/// Barra sotto il Mac controllato: chiusura, tasti che mancano al dispositivo, tastiera. Si può ridurre.
struct ControlBar: View {
    let keyboard: RemoteKeyboard
    let pointer: PointerController
    let disconnect: () -> Void
    @State private var isExpanded = true

    var body: some View {
        HStack(spacing: 8) {
            if isExpanded {
                BarButton(symbol: "xmark", label: "action.disconnect_mac", tint: Theme.danger, action: disconnect)
                    .accessibilityIdentifier("bar-disconnect")
                BarButton(symbol: pointer.mode == .trackpad ? "rectangle.and.hand.point.up.left" : "hand.tap", label: .key("pointer.\(pointer.mode.rawValue)")) {
                    pointer.mode = pointer.mode == .trackpad ? .direct : .trackpad
                }
                .accessibilityIdentifier("bar-pointer")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { keys }.frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.center)
                BarButton(symbol: "keyboard", label: "key.keyboard", isOn: keyboard.isOnScreen) { keyboard.isOnScreen.toggle() }
                    .accessibilityIdentifier("bar-keyboard")
            } else {
                Spacer()
            }
            BarButton(symbol: isExpanded ? "chevron.down" : "chevron.up", label: isExpanded ? "action.collapse" : "action.expand") {
                withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
            }
            .accessibilityIdentifier("bar-toggle")
        }
        .padding(.horizontal, 12).padding(.vertical, isExpanded ? 6 : 0)
        .frame(maxWidth: .infinity)
        .background(Theme.bar.ignoresSafeArea())
        .foregroundStyle(.white)
    }

    @ViewBuilder private var keys: some View {
        ForEach(RemoteKeyboard.Modifier.allCases, id: \.self) { modifier in
            BarButton(symbol: modifier.symbol, label: .key("key.\(modifier)"), isOn: keyboard.latched.contains(modifier)) { keyboard.toggle(modifier) }
                .accessibilityIdentifier("bar-\(modifier)")
        }
        Divider().frame(height: 22)
        ForEach(RemoteKeyboard.Key.bar, id: \.self) { key in
            BarButton(symbol: key.symbol, label: .key("key.\(key)")) { keyboard.tap(key) }
                .accessibilityIdentifier("bar-\(key)")
        }
    }
}

struct BarButton: View {
    let symbol: String
    let label: LocalizedStringKey
    var tint = Color.white
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isOn ? .white : tint)
                .frame(width: 44, height: 36)
                .background(isOn ? Theme.accent : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
