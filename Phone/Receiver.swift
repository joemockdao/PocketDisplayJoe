import Network
import Observation

/// Attende i Mac abbinati e passa il collegamento allo `StreamPlayer`. Due porte d'ingresso, una connessione alla volta:
/// - **cavo**: porta `Wire.port` solo su loopback (il Mac arriva via usbmuxd), senza cifratura;
/// - **Wi-Fi**: porta qualsiasi, annunciata con Bonjour e protetta da TLS con le chiavi dei Mac abbinati
///   (attiva solo dopo il primo abbinamento via cavo).
/// Il cavo ha la precedenza: una connessione Wi-Fi non scalza una sessione via cavo.
@Observable
@MainActor
final class Receiver {
    private(set) var wirelessActive = false

    private let player: StreamPlayer
    private let macs: MacStore
    private var purpose: Purpose?      // `nil` = fermo
    private var cableListener: NWListener?
    private var wifiListener: NWListener?
    private var link: Link?
    private var linkViaCable = false

    init(player: StreamPlayer, macs: MacStore) { self.player = player; self.macs = macs }

    /// `.extend`: secondo schermo, via cavo e Wi-Fi. `.pair`: attende solo il cavo per ricevere la chiave.
    func start(for purpose: Purpose) {
        guard purpose != self.purpose else { return }
        stop()
        self.purpose = purpose
        startCableListener()
        refreshWireless()
    }

    func stop() {
        purpose = nil
        cableListener?.cancel(); cableListener = nil
        wifiListener?.cancel(); wifiListener = nil
        wirelessActive = false
        link?.cancel(); link = nil
    }

    // MARK: Listener

    private func startCableListener() {
        guard purpose != nil, cableListener == nil else { return }
        let params = Link.tcp()
        params.allowLocalEndpointReuse = true
        params.requiredInterfaceType = .loopback
        cableListener = makeListener(params, port: Wire.port, onLink: { [weak self] in self?.accept($0, viaCable: true) },
                                     onFailure: { [weak self] in self?.cableListener = nil; self?.startCableListener() })
    }

    /// (Ri)crea il listener Wi-Fi con le chiavi correnti; senza chiavi non annuncia nulla sulla rete.
    func refreshWireless() {
        wifiListener?.cancel()
        wifiListener = nil
        let keys = macs.all.map(\.key)
        guard purpose == .extend, !keys.isEmpty else { wirelessActive = false; return }
        wifiListener = makeListener(Link.secure(keys: keys), port: nil,
                                    service: NWListener.Service(type: "_pocketdisplay._tcp",
                                                                txtRecord: NWTXTRecord(["id": Identity.deviceID.uuidString])),
                                    onLink: { [weak self] in self?.accept($0, viaCable: false) },
                                    onFailure: { [weak self] in self?.refreshWireless() })
        wirelessActive = wifiListener != nil
    }

    private func makeListener(_ params: NWParameters, port: UInt16?, service: NWListener.Service? = nil,
                              onLink: @escaping @MainActor (Link) -> Void, onFailure: @escaping @MainActor () -> Void) -> NWListener? {
        guard let listener = try? port.map({ try NWListener(using: params, on: NWEndpoint.Port(rawValue: $0)!) }) ?? NWListener(using: params)
        else { return nil }
        listener.service = service
        listener.newConnectionHandler = { connection in Task { @MainActor in onLink(Link(connection)) } }
        listener.stateUpdateHandler = { state in
            if case .failed = state { Task { @MainActor in onFailure() } }
        }
        listener.start(queue: .main)
        return listener
    }

    // MARK: Sessione

    private func accept(_ new: Link, viaCable: Bool) {
        guard let purpose, viaCable || link == nil || !linkViaCable else { return new.cancel() }   // il cavo ha la precedenza
        link?.cancel()
        link = new
        linkViaCable = viaCable
        Task {
            do {
                try await new.start()
                try await player.play(new, for: purpose, playout: viaCable ? 0 : VideoSink.networkPlayout) { [weak self] mac in
                    guard viaCable else { return }   // la chiave si accetta solo dal cavo, mai dalla rete
                    self?.paired(with: mac)
                }
            } catch {}
            new.cancel()
            if link === new { link = nil }
        }
    }

    private func paired(with mac: PairedMac) {
        let isNew = !macs.all.contains { $0.key == mac.key }
        macs.save(mac)
        if isNew { refreshWireless() }
        if purpose == .pair { link?.cancel() }
    }
}
