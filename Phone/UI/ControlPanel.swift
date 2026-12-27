import SwiftUI

/// Controllo remoto: i Mac abbinati, oppure come abbinare il primo.
struct ControlPanel: View {
    let model: ClientModel
    @State private var editing: PairedMac?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.macs.all.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    StepRow(symbol: "cable.connector", title: "step.pair.title", detail: "step.pair.detail")
                    StepRow(symbol: "network", title: "step.tailscale.title", detail: "step.tailscale.detail")
                    StepRow(symbol: "switch.2", title: "step.enable.title", detail: "step.enable.detail")
                }
                .card(padding: 20)
            } else {
                ForEach(model.macs.all) { mac in
                    MacRow(mac: mac, state: model.remote.mac?.id == mac.id ? model.remote.state : .idle,
                           connect: { model.remote.connect(to: mac) }, cancel: model.disconnect,
                           edit: { editing = mac }, forget: { model.forget(mac) })
                }
                Text("remote.hint").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
        }
        .sheet(item: $editing) { mac in
            AddressEditor(mac: mac) { model.macs.setAddress($0, for: mac) }
        }
    }
}

/// Un Mac: tocco per collegarsi, menu per indirizzo e rimozione, esito dell'ultimo tentativo.
private struct MacRow: View {
    let mac: PairedMac
    let state: RemoteClient.State
    let connect: () -> Void
    let cancel: () -> Void
    let edit: () -> Void
    let forget: () -> Void

    private var isBusy: Bool { state == .connecting || state == .connected }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button(action: isBusy ? cancel : connect) { summary }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac-row")
                Menu {
                    Button("action.edit_address", systemImage: "pencil", action: edit)
                    Button("action.forget", systemImage: "trash", role: .destructive, action: forget)
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel("action.more")
            }
            if case .failed(let failure) = state {
                Label(.key("remote.error.\(failure.key)"), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(Theme.warning).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mac-error")
            }
        }
        .card()
        .animation(.easeInOut(duration: 0.2), value: state)
    }

    private var summary: some View {
        HStack(spacing: 12) {
            Image(systemName: "desktopcomputer").font(.title3).foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: mac.name).font(.headline).lineLimit(1)
                Group {
                    if isBusy { Text("remote.connecting") } else { Text(verbatim: mac.candidates.first ?? "") }
                }
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if isBusy { ProgressView() } else {
                Text("action.connect").font(.subheadline.weight(.semibold)).fixedSize()
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Theme.accent, in: Capsule())
            }
        }
        .contentShape(Rectangle())
    }
}
