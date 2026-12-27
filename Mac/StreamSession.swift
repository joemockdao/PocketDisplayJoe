import CoreMedia
import Foundation
import os

private extension UUID {
    /// 32 bit stabili derivati dall'UUID (FNV-1a): stesso dispositivo = stesso display.
    var serial: UInt32 { data.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 } }
}

/// Una sessione con un dispositivo: hello → schermo da trasmettere → cattura → encoder → rete,
/// e in senso inverso tocchi e tasti → eventi di macOS. Termina quando il collegamento cade.
final class StreamSession: @unchecked Sendable {   // stato mutabile protetto da `queue`
    enum Failure: Error { case unexpectedMessage, displayCreation, incompatible }
    enum Event { case paired, streaming(StreamInfo) }

    static let fps = 60
    private static let bitsPerPixel = 0.1

    private let link: Link
    private let transport: Transport
    private let queue = DispatchQueue(label: "pocketdisplay.pipeline", qos: .userInteractive)

    /// Contatori del secondo corrente (scritti da più thread), stampati nel log `stats`.
    private struct Stats { var encoded = 0, skipped = 0, bytes = 0, keyframes = 0 }
    private let stats = OSAllocatedUnfairLock(initialState: Stats())
    private static let log = Logger(subsystem: "it.joe.pocketdisplay.mac", category: "stats")

    // Stato della pipeline: toccato solo da `queue`.
    private var encoder: VideoEncoder?
    private var rate = RateController(ceiling: 0)
    private var lastFrame: (pixels: CVPixelBuffer, pts: CMTime)?
    private var needsKeyframe = true
    private var retryScheduled = false
    private var refinement: DispatchWorkItem?
    private static let refinements = 24
    private static let refinementInterval = 0.08

    init(link: Link, transport: Transport) { self.link = link; self.transport = transport }

    /// `onEvent` segnala abbinamento e avvio del video. Lancia quando la sessione finisce; chiudere `link` spetta a chi chiama.
    func run(onEvent: @escaping (Event) -> Void) async throws {
        let hello = try await greeting()
        if transport == .cable {   // canale già autenticato: il dispositivo riceve chiave e indirizzi
            link.send(.pair(PairedPhones.invitation(for: hello)))
            onEvent(.paired)
        }
        guard hello.purpose != .pair else {
            while true { _ = try await link.receive() }   // il dispositivo chiude appena ha salvato la chiave
        }

        let wake = hello.purpose == .control ? WakeLock(reason: "PocketDisplayJoe") : nil
        let display = try await makeDisplay(for: hello)   // vive (e con lui il display virtuale) fino a fine sessione
        defer { display.restore(); withExtendedLifetime(wake) {} }
        let size = display.streamSize
        let codec = try startEncoder(preferHEVC: hello.supportsHEVC, size: size, cautious: hello.purpose == .control)
        defer { queue.sync { encoder = nil; refinement?.cancel() } }

        let capture = ScreenCapture(queue: queue)
        capture.onFrame = { [weak self] pixels, pts in self?.handle(pixels, pts) }
        capture.onStop = { [link] _ in link.cancel() }   // senza cattura la sessione non ha senso: si chiude e si riparte
        link.send(.config(StreamConfig(codec: codec, width: size.width, height: size.height, fps: Self.fps)))
        await display.prepare()
        try await capture.start(displayID: display.id, width: size.width, height: size.height, fps: Self.fps,
                                showsCursor: hello.purpose == .extend)   // nel controllo remoto lo disegna il dispositivo
        defer { Task { await capture.stop() } }
        onEvent(.streaming(StreamInfo(codec: codec, width: size.width, height: size.height, fps: Self.fps, transport: transport, purpose: hello.purpose)))

        let housekeeping = Task { await everySecond(watching: display) }
        defer { housekeeping.cancel() }
        let cursor = hello.purpose == .control ? Task { @MainActor [link] in
            await CursorMonitor(bounds: { display.bounds }, send: link.send).run()
        } : nil
        defer { cursor?.cancel() }
        try await receiveInput(for: display, allowsKeyboard: hello.purpose == .control)
    }

    private func greeting() async throws -> Hello {
        let first: Message
        do { first = try await link.receive() }
        catch Link.Failure.malformed { throw Failure.incompatible }   // app del dispositivo di una versione diversa
        guard case .hello(let hello) = first, transport.allows(hello.purpose) else { throw Failure.unexpectedMessage }
        return hello
    }

    private func makeDisplay(for hello: Hello) async throws -> DisplaySource {
        let screen = PixelSize(width: hello.width, height: hello.height).even
        if hello.purpose == .control, !hello.adaptsDisplay { return MainDisplay(fitting: screen) }
        let virtual = await MainActor.run { VirtualDisplay(name: hello.name, serial: hello.id.serial, size: screen) }
        switch hello.purpose {
        case .control: return virtual.map(AdaptedDisplay.init) ?? MainDisplay(fitting: screen)
        default:
            guard let virtual else { throw Failure.displayCreation }
            return virtual
        }
    }

    private func receiveInput(for display: DisplaySource, allowsKeyboard: Bool) async throws {
        let input = await InputInjector(allowsKeyboard: allowsKeyboard) { display.bounds }
        do {
            while true {
                let message = try await link.receive()
                switch message {
                case .keyframeRequest: queue.async { self.needsKeyframe = true; self.encodeLast() }
                case .ack(let time): queue.async { self.rate.acknowledged(time, at: Self.now) }
                default: await input.handle(message)
                }
            }
        } catch {
            await input.releaseAll()
            throw error
        }
    }

    /// Una volta al secondo: adatta il bitrate, controlla che lo schermo sia ancora quello, scrive le statistiche.
    private func everySecond(watching display: DisplaySource) async {
        while (try? await Task.sleep(for: .seconds(1))) != nil {
            if display.isStale { return link.cancel() }
            queue.async { if let bitrate = self.rate.adapt() { self.encoder?.setBitrate(bitrate) } }
            let s = stats.withLock { let v = $0; $0 = Stats(); return v }
            guard s.encoded + s.skipped > 0 else { continue }   // schermo fermo: niente da dire
            let kbps = queue.sync { rate.bitrate / 1000 }
            Self.log.info("fps=\(s.encoded) saltati=\(s.skipped) kB/s=\(s.bytes / 1024) keyframe=\(s.keyframes) obiettivo=\(kbps)kb/s")
        }
    }

    // MARK: Encoder

    /// HEVC se il dispositivo lo decodifica e questo Mac lo codifica; altrimenti H.264 (più banda: +50%).
    private func startEncoder(preferHEVC: Bool, size: PixelSize, cautious: Bool) throws -> Codec {
        #if DEBUG
        let forceH264 = UserDefaults.standard.bool(forKey: "forceH264")   // prova del ripiego: `-forceH264 YES`
        #else
        let forceH264 = false
        #endif
        guard preferHEVC, !forceH264 else { return try startEncoder(.h264, size: size, cautious: cautious) }
        do { return try startEncoder(.hevc, size: size, cautious: cautious) } catch { return try startEncoder(.h264, size: size, cautious: cautious) }
    }

    private func startEncoder(_ codec: Codec, size: PixelSize, cautious: Bool) throws -> Codec {
        let bitrate = Int(Double(size.width * size.height * Self.fps) * Self.bitsPerPixel * (codec == .h264 ? 1.5 : 1))
        let controller = RateController(ceiling: bitrate, cautious: cautious)
        let new = try VideoEncoder(codec: codec, width: size.width, height: size.height, fps: Self.fps, bitrate: controller.bitrate)
        new.onOutput = { [weak self] output in self?.queue.async { self?.transmit(output) } }
        queue.sync { encoder = new; rate = controller }
        return codec
    }

    // MARK: Pipeline (su `queue`)

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    private func transmit(_ output: VideoEncoder.Output) {
        if let sets = output.parameterSets { link.send(.parameterSets(sets)) }
        link.send(.frame(output.data, keyframe: output.keyframe, time: output.micros))
        rate.sent(output.micros, at: Self.now)
        stats.withLock { $0.encoded += 1; $0.bytes += output.data.count; $0.keyframes += output.keyframe ? 1 : 0 }
    }

    private func handle(_ pixels: CVPixelBuffer, _ pts: CMTime) {
        lastFrame = (pixels, pts)
        encodeLast()
        refine(times: Self.refinements)
    }

    /// Schermo fermo = nessun nuovo frame: resterebbe a video l'ultimo, compresso in fretta durante il movimento.
    /// Ricodificandolo qualche volta l'immagine torna nitida in 1-2 secondi, poi non si invia più nulla.
    private func refine(times: Int) {
        refinement?.cancel()
        guard times > 0 else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, let last = self.lastFrame else { return }
            // Il timestamp segue il tempo reale: se restasse fermo l'encoder non avrebbe nuovi bit da spendere.
            self.lastFrame = (last.pixels, last.pts + CMTime(seconds: Self.refinementInterval, preferredTimescale: 1000))
            self.encodeLast()
            self.refine(times: times - 1)
        }
        refinement = work
        queue.asyncAfter(deadline: .now() + Self.refinementInterval, execute: work)
    }

    /// Se la rete è intasata il frame viene scartato *prima* della codifica (i riferimenti P restano
    /// validi) e ritentato a breve, così uno schermo che si ferma non resta mai con l'immagine vecchia.
    private func encodeLast() {
        guard let (pixels, pts) = lastFrame, let encoder else { return }
        guard !link.isCongested, !rate.isCongested(at: Self.now) else { stats.withLock { $0.skipped += 1 }; return scheduleRetry() }
        encoder.encode(pixels, pts: pts, keyframe: needsKeyframe)
        needsKeyframe = false
    }

    private func scheduleRetry() {
        guard !retryScheduled else { return }
        retryScheduled = true
        queue.asyncAfter(deadline: .now() + .milliseconds(20)) { [weak self] in
            self?.retryScheduled = false
            self?.encodeLast()
        }
    }
}
