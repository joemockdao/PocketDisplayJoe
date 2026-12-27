import Foundation

/// Adatta il video alla rete. Il dispositivo conferma ogni frame: se la conferma tarda rispetto al percorso
/// migliore osservato, i frame si stanno accodando → si saltano, e il bitrate scende; quando la rete regge, risale.
struct RateController {
    private static let tolerance = 0.12        // ritardo di accodamento accettato (s)
    private static let firstTrip = 0.5         // attesa concessa finché non si conosce il percorso (s)
    private static let drift = 0.0002          // il percorso migliore risale piano: segue cambi di rete duraturi

    let ceiling: Int
    private(set) var bitrate: Int
    private var inFlight: [(id: UInt64, sentAt: Double)] = []
    private var bestTrip: Double?
    private var wasCongested = false
    private var isProbing: Bool            // rete sconosciuta: si sale in fretta fino alla prima congestione

    /// `cautious`: si parte da un sesto del massimo, per non intasare subito una rete lenta.
    init(ceiling: Int, cautious: Bool = false) {
        self.ceiling = ceiling
        bitrate = cautious ? ceiling / 6 : ceiling
        isProbing = cautious
    }

    private var floor: Int { min(ceiling, 600_000) }

    mutating func sent(_ id: UInt64, at now: Double) { inFlight.append((id, now)) }

    mutating func acknowledged(_ id: UInt64, at now: Double) {
        guard let index = inFlight.lastIndex(where: { $0.id == id }) else { return }
        let trip = now - inFlight[index].sentAt
        bestTrip = min(trip, (bestTrip ?? trip) + Self.drift)
        inFlight.removeFirst(index + 1)
    }

    mutating func isCongested(at now: Double) -> Bool {
        guard let oldest = inFlight.first else { return false }
        let congested = now - oldest.sentAt > (bestTrip.map { $0 + Self.tolerance } ?? Self.firstTrip)
        wasCongested = wasCongested || congested
        return congested
    }

    /// Da chiamare una volta al secondo: restituisce il nuovo bitrate se è cambiato.
    mutating func adapt() -> Int? {
        let next = wasCongested ? max(floor, bitrate * 7 / 10) : min(ceiling, bitrate * (isProbing ? 15 : 11) / 10)
        if wasCongested { isProbing = false }
        wasCongested = false
        guard next != bitrate else { return nil }
        bitrate = next
        return next
    }
}
