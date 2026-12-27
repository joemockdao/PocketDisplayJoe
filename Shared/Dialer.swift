import Foundation
import Network

/// Apre il collegamento verso un Mac provando insieme tutti i suoi indirizzi: vince il primo che risponde.
/// Così lo stesso Mac si raggiunge in casa (nome `.local`) e fuori (Tailscale) senza scegliere nulla.
enum Dialer {
    enum Failure: Error, Equatable { case unreachable, unauthorized }

    static func connect(to addresses: [String], port: UInt16 = Wire.remotePort, key: PairingKey, timeout: Duration = .seconds(8)) async throws -> Link {
        try await withThrowingTaskGroup(of: Link?.self) { group in
            for address in addresses {
                group.addTask {
                    let link = Link(host: address, port: port, using: Link.secure(keys: [key]))
                    do { try await link.start() }
                    catch NWError.tls { throw Failure.unauthorized }   // il Mac risponde ma non riconosce la chiave
                    return link
                }
            }
            group.addTask { try await Task.sleep(for: timeout); return nil }

            var winner: Link?
            var failure = Failure.unreachable
            var pending = addresses.count
            while pending > 0, let result = await group.nextResult() {
                if case .success(let link?) = result { winner = link; break }
                if case .success = result { break }   // tempo scaduto
                if case .failure(Failure.unauthorized) = result { failure = .unauthorized }
                pending -= 1
            }
            group.cancelAll()
            while let late = await group.nextResult() { if case .success(let link?) = late { link.cancel() } }
            try Task.checkCancellation()
            guard let winner else { throw failure }
            return winner
        }
    }
}
