import SwiftUI

/// Schermata iniziale: cos'è l'app, scelta della modalità e contenuto di quella scelta.
struct HomeView: View {
    @Bindable var model: ClientModel

    var body: some View {
        GeometryReader { screen in
            let isWide = screen.size.width > screen.size.height
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 40)) : AnyLayout(VStackLayout(spacing: 32))
            ScrollView {
                layout {
                    header.frame(maxWidth: isWide ? 260 : 440, alignment: .leading)
                    content.frame(maxWidth: isWide ? 420 : 440, alignment: .leading).layoutPriority(1)
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.backdrop.ignoresSafeArea())
        .foregroundStyle(.white)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppLogo(kind: .phone, size: 76)
                .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            Text("app.name").font(.system(size: 34, weight: .bold, design: .rounded)).minimumScaleFactor(0.7).lineLimit(1)
            Text("app.tagline").font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            ModePicker(selection: $model.mode)
            switch model.mode {
            case .extend: ExtendPanel(isWirelessActive: model.receiver.wirelessActive)
            case .control: ControlPanel(model: model)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.mode)
    }
}

/// Scelta tra secondo schermo e controllo remoto.
private struct ModePicker: View {
    @Binding var selection: ClientMode

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ClientMode.allCases, id: \.self) { mode in
                let isSelected = mode == selection
                Button { selection = mode } label: {
                    Label(.key("mode.\(mode.rawValue)"), systemImage: mode.symbol)
                        .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? .white : .secondary)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("mode-\(mode.rawValue)")
            }
        }
        .padding(4)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Secondo schermo: si attende il Mac, che si collega da solo.
private struct ExtendPanel: View {
    let isWirelessActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HowItWorks().card(padding: 20)
            HStack(spacing: 10) {
                PulseDot()
                Text("phone.waiting").font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 4)
            Label(isWirelessActive ? "phone.wifi.ready" : "phone.wifi.pair", systemImage: isWirelessActive ? "wifi" : "wifi.slash")
                .font(.caption).foregroundStyle(isWirelessActive ? Theme.success : .secondary)
                .padding(.horizontal, 4)
        }
    }
}
