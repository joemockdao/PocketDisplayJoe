import Foundation
import Observation

/// Come il dito comanda il puntatore. `rawValue` è il frammento delle chiavi `pointer.<nome>`.
enum PointerMode: String {
    case trackpad   // il dito sposta il puntatore, come sul trackpad di un MacBook
    case direct     // si clicca dove si tocca
}

/// Stato del puntatore e dell'inquadratura; traduce i gesti in messaggi per il Mac.
/// La posizione si aggiorna subito qui, senza attendere il video: il puntatore non sembra mai in ritardo.
@Observable
@MainActor
final class PointerController {
    var mode: PointerMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "pointerMode") }
    }
    private(set) var viewport = Viewport()
    /// Posizione del puntatore sul Mac (0…1).
    private(set) var position = CGPoint(x: 0.5, y: 0.5)
    /// Forma attuale (freccia, testo, mano…); `nil` finché il Mac non la invia.
    private(set) var shape: Cursor.Shape?

    @ObservationIgnored private let send: (Message) -> Void
    @ObservationIgnored private var lastInput = Date.distantPast
    @ObservationIgnored private var coasting: Task<Void, Never>?

    init(defaultMode: PointerMode, send: @escaping (Message) -> Void) {
        mode = UserDefaults.standard.string(forKey: "pointerMode").flatMap(PointerMode.init) ?? defaultMode
        self.send = send
    }

    var isZoomed: Bool { viewport.zoom > 1.01 }

    // MARK: Inquadratura

    func layout(bounds: CGSize, video: CGSize, fillsWidth: Bool) {
        var next = viewport
        next.bounds = bounds
        next.video = video
        next.fillsWidth = fillsWidth
        if fillsWidth != viewport.fillsWidth || bounds != viewport.bounds { next.reveal(position) }
        if next != viewport { viewport = next }
    }

    func zoom(by factor: CGFloat, around anchor: CGPoint, pan: CGPoint) {
        // In modalità trackpad si ingrandisce dov'è il puntatore, così non esce mai dall'inquadratura.
        viewport.zoom(by: factor, around: mode == .trackpad ? viewport.position(of: position) : anchor)
        viewport.pan(by: pan)
    }

    func resetZoom() { viewport.reset() }

    // MARK: Puntatore

    /// Spostamento relativo del dito (trackpad).
    func move(by delta: CGPoint, velocity: CGFloat, pressed: Bool) {
        let size = viewport.frame.size
        guard size.width > 0, size.height > 0 else { return }
        let gain = PointerSpeed.gain(velocity: velocity)
        place(CGPoint(x: position.x + delta.x * gain / size.width, y: position.y + delta.y * gain / size.height))
        viewport.reveal(position)
        post(pressed ? .moved : .hover)
    }

    /// Posizione assoluta: tocco diretto o mouse collegato.
    func move(to point: CGPoint) { place(viewport.normalized(point)) }

    func post(_ phase: Touch.Phase, delta: CGPoint = .zero) {
        lastInput = Date()
        if phase != .scroll { stopCoasting() }
        send(.touch(Touch(phase: phase, x: Float(position.x), y: Float(position.y), dx: Float(delta.x), dy: Float(delta.y))))
    }

    func click() { post(.began); post(.ended) }

    // MARK: Scorrimento

    func scroll(by delta: CGPoint) {
        stopCoasting()
        post(.scroll, delta: contentDelta(delta))
    }

    /// Inerzia: dopo il gesto la pagina rallenta da sola; qualsiasi altro tocco la ferma.
    func coast(from velocity: CGPoint) {
        guard hypot(velocity.x, velocity.y) > 250 else { return }
        coasting = Task {
            var speed = velocity
            while !Task.isCancelled, hypot(speed.x, speed.y) > 40 {
                post(.scroll, delta: contentDelta(CGPoint(x: speed.x / 60, y: speed.y / 60)))
                speed = CGPoint(x: speed.x * 0.95, y: speed.y * 0.95)
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    func stopCoasting() { coasting?.cancel(); coasting = nil }

    /// Il contenuto segue le dita: lo spostamento va riportato alla scala del Mac.
    private func contentDelta(_ delta: CGPoint) -> CGPoint {
        let scale = viewport.video.width > 0 ? max(viewport.frame.width / viewport.video.width, 0.2) : 1
        return CGPoint(x: delta.x / scale, y: delta.y / scale)
    }

    // MARK: Dal Mac

    /// Il Mac comunica forma e posizione. Mentre si usa il puntatore da qui vale quella locale, più aggiornata.
    func update(from cursor: Cursor) {
        if let shape = cursor.shape { self.shape = shape }
        if Date().timeIntervalSince(lastInput) > 0.5 { place(CGPoint(x: CGFloat(cursor.x), y: CGFloat(cursor.y))) }
    }

    func reset() {
        stopCoasting()
        viewport.reset()
        shape = nil
        lastInput = .distantPast
    }

    private func place(_ point: CGPoint) { position = CGPoint(x: point.x.clamped(to: 0...1), y: point.y.clamped(to: 0...1)) }
}
