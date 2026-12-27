import SwiftUI

/// Interruttore del controllo remoto e, quando è attivo, l'indirizzo a cui risponde questo Mac.
struct RemoteCard: View {
    @Binding var isEnabled: Bool
    let isPaired: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                StepRow(symbol: "cursorarrow.rays", title: "remote.title", detail: "remote.detail", tint: isEnabled ? Theme.success : Theme.accent)
                Toggle("remote.title", isOn: $isEnabled).labelsHidden().toggleStyle(.switch).tint(Theme.accent)
            }
            if isEnabled { status }
        }
        .card()
        .animation(.easeInOut(duration: 0.2), value: isEnabled)
    }

    @ViewBuilder private var status: some View {
        if !isPaired {
            note("remote.unpaired", symbol: "cable.connector", tint: Theme.warning)
        } else if let address = HostAddresses.tailscale {
            HStack(spacing: 6) {
                Label("remote.tailscale", systemImage: "network").foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: address).font(.caption.monospaced()).textSelection(.enabled)
            }
            .font(.caption)
        } else {
            note("remote.local_only", symbol: "wifi", tint: Theme.warning)
        }
    }

    private func note(_ text: LocalizedStringKey, symbol: String, tint: Color) -> some View {
        Label(text, systemImage: symbol).font(.caption).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
    }
}
