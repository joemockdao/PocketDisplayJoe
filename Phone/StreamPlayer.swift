import Observation
import UIKit

/// Riproduce lo stream di un Mac e gli invia l'input. Non sa chi ha aperto il collegamento:
/// lo usano sia il secondo schermo (`Receiver`) sia il controllo remoto (`RemoteClient`).
@Observable
@MainActor
final class StreamPlayer {
    /// Il Mac ha chiuso la sessione di proposito.
    struct Ended: Error { let reason: EndReason }

    /// Formato del video in corso; `nil` = nessuno stream.
    private(set) var config: StreamConfig?
    var isStreaming: Bool { config != nil }

    @ObservationIgnored let sink = VideoSink()
    @ObservationIgnored private var link: Link?
    @ObservationIgnored private var purpose = Purpose.extend
    @ObservationIgnored private var adaptsDisplay = false
    @ObservationIgnored private var screenPixels = CGSize.zero
    @ObservationIgnored private var needsHello = false

    init() {
        sink.onNeedKeyframe = { [weak self] in Task { @MainActor in self?.send(.keyframeRequest) } }
    }

    func send(_ message: Message) { link?.send(message) }

    /// Pixel dell'intero schermo utilizzabile, a prescindere da barra e tastiera.
    func screenSizeChanged(_ pixels: CGSize) {
        screenPixels = pixels
        sendHelloIfNeeded()
    }

    /// Riproduce finché il collegamento regge, poi lancia. Un nuovo stream sostituisce quello in corso.
    func play(_ new: Link, for purpose: Purpose, adaptsDisplay: Bool = false, playout: Double, onPair: (PairedMac) -> Void = { _ in },
              onCursor: (Cursor) -> Void = { _ in }) async throws {
        link?.cancel()
        link = new
        config = nil
        self.purpose = purpose
        self.adaptsDisplay = adaptsDisplay
        needsHello = true
        defer { if link === new { link = nil; config = nil } }
        sendHelloIfNeeded()
        while true {
            switch try await new.receive() {
            case .config(let config):
                sink.configure(config, playout: playout)
                self.config = config
            case .parameterSets(let sets): sink.setParameterSets(sets)
            case .frame(let data, let keyframe, let time):
                new.send(.ack(time))
                sink.enqueue(data, keyframe: keyframe, time: time)
            case .pair(let mac): onPair(mac)
            case .cursor(let cursor): onCursor(cursor)
            case .end(let reason): throw Ended(reason: reason)
            default: break
            }
        }
    }

    /// Il Mac ha bisogno delle dimensioni dello schermo: se la vista non è ancora pronta si aspetta.
    private func sendHelloIfNeeded() {
        guard needsHello, screenPixels.width > 0 else { return }
        needsHello = false
        send(.hello(Hello(width: Int(screenPixels.width), height: Int(screenPixels.height),
                          supportsHEVC: true,   // ogni dispositivo con A10+ decodifica HEVC in hardware
                          id: Identity.deviceID, name: UIDevice.current.name, purpose: purpose, adaptsDisplay: adaptsDisplay)))
    }
}
