import SwiftUI

/// Barra sotto il Mac controllato: chiusura, opzioni, tasti che mancano al dispositivo, tastiera.
struct ControlBar: View {
    let model: ClientModel
    let collapse: () -> Void

    private var keyboard: RemoteKeyboard { model.keyboard }

    var body: some View {
        HStack(spacing: 8) {
            BarButton(symbol: "xmark", label: "action.disconnect_mac", tint: Theme.danger, action: model.disconnect)
                .accessibilityIdentifier("bar-disconnect")
            OptionsMenu(pointer: model.pointer, remote: model.remote)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { keys }.frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center)
            BarButton(symbol: "keyboard", label: "key.keyboard", isOn: keyboard.isOnScreen) { keyboard.isOnScreen.toggle() }
                .accessibilityIdentifier("bar-keyboard")
            BarButton(symbol: "chevron.down", label: "action.collapse", action: collapse)
                .accessibilityIdentifier("bar-toggle")
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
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

/// Come si usa il puntatore e quale schermo si vede.
private struct OptionsMenu: View {
    @Bindable var pointer: PointerController
    @Bindable var remote: RemoteClient

    var body: some View {
        Menu {
            Picker("pointer.title", selection: $pointer.mode) {
                Label("pointer.trackpad", systemImage: "rectangle.and.hand.point.up.left").tag(PointerMode.trackpad)
                Label("pointer.direct", systemImage: "hand.tap").tag(PointerMode.direct)
            }
            Picker("screen.title", selection: $remote.adaptsDisplay) {
                Label("screen.adapted", systemImage: "arrow.up.left.and.arrow.down.right").tag(true)
                Label("screen.original", systemImage: "display").tag(false)
            }
        } label: {
            BarIcon(symbol: "slider.horizontal.3")
        }
        .pickerStyle(.inline)
        .accessibilityLabel("action.options")
        .accessibilityIdentifier("bar-options")
    }
}

private struct BarIcon: View {
    let symbol: String
    var tint = Color.white
    var isOn = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isOn ? .white : tint)
            .frame(width: 44, height: 36)
            .background(isOn ? Theme.accent : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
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
            BarIcon(symbol: symbol, tint: tint, isOn: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
