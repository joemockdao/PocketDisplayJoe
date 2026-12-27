import Foundation

/// Come è collegato il dispositivo. `rawValue` è anche l'etichetta mostrata (nomi tecnici, non tradotti).
enum Transport: String {
    case cable = "USB", wifi = "Wi-Fi"            // il Mac chiama il dispositivo
    case lan = "LAN", tailscale = "Tailscale"     // il dispositivo chiama il Mac

    /// Il controllo remoto passa solo da chi si è presentato alla porta dedicata, che l'utente può spegnere;
    /// la chiave di abbinamento viaggia solo sul cavo.
    func allows(_ purpose: Purpose) -> Bool {
        switch self {
        case .cable: purpose != .control
        case .wifi: purpose == .extend
        case .lan, .tailscale: purpose == .control
        }
    }
}

struct StreamInfo: Equatable {
    var codec: Codec
    var width: Int
    var height: Int
    var fps: Int
    var transport: Transport
    var purpose = Purpose.extend
}

/// Stato del collegamento con un dispositivo. `key` è il frammento usato nelle chiavi di localizzazione
/// (`state.<key>.title` / `.detail`).
enum LinkState: Equatable {
    case permissions, device, app, connecting, streaming(StreamInfo), failed, outdated, disconnected

    var key: String {
        switch self {
        case .permissions: "permissions"
        case .device: "device"
        case .app: "app"
        case .connecting: "connecting"
        case .streaming(let info): info.purpose == .control ? "controlled" : "streaming"
        case .failed: "failed"
        case .outdated: "outdated"
        case .disconnected: "disconnected"
        }
    }

    var isStreaming: Bool { if case .streaming = self { true } else { false } }

    /// Con più sessioni attive, il pannello mostra quella "più avanti".
    var priority: Int {
        switch self {
        case .streaming(let info): info.purpose == .control ? 5 : 4   // chi controlla il Mac dev'essere sempre visibile
        case .connecting: 3
        case .failed, .outdated, .disconnected: 2
        case .app: 1
        case .device, .permissions: 0
        }
    }
}
