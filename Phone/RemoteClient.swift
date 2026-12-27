import Foundation
import Observation

/// Controllo remoto lato dispositivo: chiama il Mac, resta collegato e si ricollega se la rete cade.
@Observable
@MainActor
final class RemoteClient {
    enum Failure: Equatable {
        case unreachable, unauthorized, ended(EndReason)

        /// Frammento della chiave di localizzazione `remote.error.<key>`.
        var key: String {
            switch self {
            case .unreachable: "unreachable"
            case .unauthorized: "unauthorized"
            case .ended(let reason): "\(reason)"
            }
        }
    }
    enum State: Equatable { case idle, connecting, connected, failed(Failure) }

    private(set) var state = State.idle
    /// Ultimo Mac scelto: `state` si riferisce a lui.
    private(set) var mac: PairedMac?

    /// Il Mac adotta le misure di questo schermo (niente bande nere, testo Retina) invece di mostrare il proprio.
    var adaptsDisplay: Bool {
        didSet { UserDefaults.standard.set(adaptsDisplay, forKey: "adaptsDisplay"); reconnect() }
    }

    private static let retries = 5
    private let player: StreamPlayer
    private let pointer: PointerController
    private var task: Task<Void, Never>?

    init(player: StreamPlayer, pointer: PointerController, adaptsByDefault: Bool) {
        self.player = player
        self.pointer = pointer
        adaptsDisplay = UserDefaults.standard.object(forKey: "adaptsDisplay") == nil ? adaptsByDefault : UserDefaults.standard.bool(forKey: "adaptsDisplay")
    }

    /// Il dispositivo è stato ruotato: lo schermo su misura va rifatto.
    func screenRotated() { if adaptsDisplay { reconnect() } }

    private func reconnect() {
        guard state == .connected, let mac else { return }
        connect(to: mac)
    }

    func connect(to mac: PairedMac) {
        task?.cancel()
        self.mac = mac
        state = .connecting
        task = Task { await run(mac) }
    }

    func disconnect() {
        task?.cancel()
        task = nil
        state = .idle
    }

    /// Il primo tentativo fallito si mostra subito; dopo una sessione riuscita si riprova qualche volta.
    private func run(_ mac: PairedMac) async {
        var attemptsLeft = 1
        var failure = Failure.unreachable
        while attemptsLeft > 0, !Task.isCancelled {
            attemptsLeft -= 1
            do {
                let link = try await Dialer.connect(to: mac.candidates, key: mac.key)
                state = .connected
                attemptsLeft = Self.retries
                try await withTaskCancellationHandler {
                    defer { link.cancel() }
                    try await player.play(link, for: .control, adaptsDisplay: adaptsDisplay, playout: VideoSink.networkPlayout, onCursor: pointer.update)
                } onCancel: { link.cancel() }
            } catch let ended as StreamPlayer.Ended {
                failure = .ended(ended.reason)
                break
            } catch Dialer.Failure.unauthorized {
                failure = .unauthorized
                break
            } catch { failure = .unreachable }
            guard !Task.isCancelled, attemptsLeft > 0 else { break }
            state = .connecting
            try? await Task.sleep(for: .seconds(1))
        }
        if !Task.isCancelled { state = .failed(failure) }
    }
}
