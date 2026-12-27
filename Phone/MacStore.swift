import Foundation
import Observation

/// Elenco osservabile dei Mac abbinati (i dati stanno nel portachiavi).
@Observable
@MainActor
final class MacStore {
    private(set) var all = PairedMacs.all

    func save(_ mac: PairedMac) { PairedMacs.save(mac); reload() }
    func forget(_ mac: PairedMac) { PairedMacs.forget(mac.id); reload() }

    /// Testo vuoto = si torna agli indirizzi automatici.
    func setAddress(_ text: String, for mac: PairedMac) {
        let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        PairedMacs.setAddress(address.isEmpty ? nil : address, for: mac)
        reload()
    }

    private func reload() { all = PairedMacs.all }
}
