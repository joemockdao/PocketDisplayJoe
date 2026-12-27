import Foundation
import Network
import os

/// Ascolta le richieste di controllo remoto. Accetta solo TLS con la chiave di un dispositivo abbinato
/// e una sessione alla volta: l'ultima arrivata sostituisce la precedente.
@MainActor
final class RemoteHost {
    private nonisolated static let log = Logger(subsystem: "it.joe.pocketdisplay.mac", category: "remote")

    /// `nil` = nessuna sessione in corso.
    var onState: ((LinkState?) -> Void)?

    private var keys: [PairingKey] = []
    private var listener: NWListener?
    private var session: Link?
    private var running: Task<Void, Never>?

    /// (Ri)avvia l'ascolto con queste chiavi; senza chiavi si spegne.
    func listen(keys: [PairingKey]) {
        guard keys != self.keys else { return }
        self.keys = keys
        restart()
    }

    func endSession(_ reason: EndReason) {
        session?.finish(with: .end(reason))
        session = nil
        onState?(nil)
    }

    /// La porta si può riaprire solo dopo che il vecchio listener l'ha liberata.
    private func restart() {
        guard let old = listener else { return open() }
        listener = nil
        old.stateUpdateHandler = { [weak self] state in
            if case .cancelled = state { Task { @MainActor in self?.open() } }
        }
        old.cancel()
    }

    private func open() {
        guard listener == nil, !keys.isEmpty else { return }
        let parameters = Link.secure(keys: keys)
        parameters.allowLocalEndpointReuse = true
        // Con il socket doppio IPv6+IPv4 predefinito le connessioni dirette all'IP Tailscale non arrivano: solo IPv4.
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        guard let new = try? NWListener(using: parameters, on: NWEndpoint.Port(rawValue: Wire.remotePort)!) else { return }
        new.newConnectionHandler = { [weak self] connection in Task { @MainActor in self?.accept(Link(connection)) } }
        new.stateUpdateHandler = { [weak self] state in
            Self.log.info("ascolto: \(String(describing: state), privacy: .public)")
            if case .failed = state { Task { @MainActor in self?.retry() } }
        }
        new.start(queue: .main)
        listener = new
    }

    /// Porta occupata da altri o rete appena cambiata: si riprova con calma.
    private func retry() {
        listener = nil
        Task { try? await Task.sleep(for: .seconds(2)); open() }
    }

    private func accept(_ link: Link) {
        Task {
            guard (try? await link.start()) != nil else { return }   // chiave sconosciuta: l'handshake TLS è fallito
            guard Permission.missing.isEmpty else { return link.finish(with: .end(.permissions)) }
            session?.finish(with: .end(.replaced))
            session = link
            let previous = running
            let current = Task { await previous?.value; await serve(link) }   // la vecchia sessione deve prima ripristinare gli schermi
            running = current
        }
    }

    private func serve(_ link: Link) async {
        guard session === link else { return link.cancel() }   // sostituita mentre era in attesa
        onState?(.connecting)
        do {
            let transport: Transport = Tailscale.contains(link.remoteEndpoint) ? .tailscale : .lan
            try await StreamSession(link: link, transport: transport).run { event in
                Task { @MainActor in
                    guard self.session === link, case .streaming(let info) = event else { return }
                    self.onState?(.streaming(info))
                }
            }
        } catch {
            Self.log.error("sessione terminata: \(String(describing: error), privacy: .public)")
            // Rete caduta: il dispositivo si ricollega da solo. Qualsiasi altro errore si ripeterebbe: va comunicato.
            if error is NWError || error is Link.Failure { link.cancel() } else { link.finish(with: .end(.failed)) }
        }
        if session === link { session = nil; onState?(nil) }
    }
}
