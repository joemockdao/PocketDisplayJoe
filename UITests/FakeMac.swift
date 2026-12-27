import Foundation
import Network
import os

/// Finto Mac per i test dell'interfaccia: si abbina come via cavo, accetta il controllo remoto e registra l'input.
final class FakeMac {
    let identity: PairedMac
    private let received = OSAllocatedUnfairLock(initialState: [Message]())
    private let link = OSAllocatedUnfairLock(initialState: Link?.none)
    private var listener: NWListener?

    init(key: PairingKey = .random()) {
        identity = PairedMac(id: UUID(), name: "Mac di prova", key: key, addresses: ["127.0.0.1"])
    }

    var messages: [Message] { received.withLock { $0 } }
    func clear() { received.withLock { $0 = [] } }

    /// Si collega alla porta del cavo e consegna la chiave.
    func pair() async throws -> Hello {
        for _ in 0..<50 {
            let cable = Link(host: "127.0.0.1", port: Wire.port)
            if (try? await cable.start()) != nil, case .hello(let hello)? = try? await cable.receive() {
                cable.send(.pair(identity))
                _ = try? await cable.receive()   // il dispositivo chiude dopo aver salvato
                return hello
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw CancellationError()
    }

    func listen(keys: [PairingKey]? = nil) throws {
        let parameters = Link.secure(keys: keys ?? [identity.key])
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: Wire.remotePort)!)
        listener.newConnectionHandler = { [received, link] connection in
            Task {
                let new = Link(connection)
                guard (try? await new.start()) != nil else { return }
                link.withLock { $0 = new }
                new.send(.config(StreamConfig(codec: .hevc, width: 1920, height: 1080, fps: 60)))
                new.send(.cursor(Cursor(x: 0.5, y: 0.5)))
                while let message = try? await new.receive() { received.withLock { $0.append(message) } }
            }
        }
        listener.start(queue: .global())
        self.listener = listener
    }

    func drop() { link.withLock { $0?.cancel() } }
    func end(_ reason: EndReason) { link.withLock { $0?.finish(with: .end(reason)) } }
    func stop() { drop(); listener?.cancel(); listener = nil }
}
