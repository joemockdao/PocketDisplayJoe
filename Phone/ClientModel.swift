import Foundation
import Observation
import UIKit

/// Le due funzioni dell'app sul dispositivo. `rawValue` è il frammento delle chiavi `mode.<nome>`.
enum ClientMode: String, CaseIterable {
    case extend, control

    var symbol: String { self == .extend ? "rectangle.on.rectangle" : "cursorarrow.rays" }
}

/// Mette insieme i componenti e decide chi è attivo in base alla modalità scelta.
@Observable
@MainActor
final class ClientModel {
    let player: StreamPlayer
    let macs: MacStore
    let receiver: Receiver
    let remote: RemoteClient
    let keyboard: RemoteKeyboard
    let pointer: PointerController

    var mode = UserDefaults.standard.string(forKey: "mode").flatMap(ClientMode.init) ?? .extend {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "mode")
            refresh()
        }
    }

    /// Il Mac è a schermo e comandabile.
    var isControlling: Bool { mode == .control && player.isStreaming }

    init() {
        let player = StreamPlayer(), macs = MacStore()
        self.player = player
        self.macs = macs
        receiver = Receiver(player: player, macs: macs)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        pointer = PointerController(defaultMode: isPad ? .direct : .trackpad) { player.send($0) }
        remote = RemoteClient(player: player, pointer: pointer, adaptsByDefault: isPad)
        keyboard = RemoteKeyboard { player.send($0) }
    }

    /// Accende i componenti della modalità corrente e spegne gli altri.
    func refresh() {
        switch mode {
        case .extend:
            remote.disconnect()
            receiver.start(for: .extend)
        case .control:
            if macs.all.isEmpty { receiver.start(for: .pair) } else { receiver.stop() }
        }
    }

    func disconnect() {
        keyboard.reset()
        pointer.reset()
        remote.disconnect()
    }

    func forget(_ mac: PairedMac) {
        if remote.mac?.id == mac.id { remote.disconnect() }
        macs.forget(mac)
        receiver.refreshWireless()
        refresh()
    }
}
