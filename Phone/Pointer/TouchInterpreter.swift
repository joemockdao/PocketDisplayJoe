import UIKit

/// Interpreta un dito sullo schermo. Una strategia per modalità: `ScreenView` si occupa solo dei gesti a due dita.
@MainActor
protocol TouchInterpreter: AnyObject {
    func began(at point: CGPoint)
    func moved(to point: CGPoint, time: TimeInterval)
    func ended()
    /// Il tocco è diventato un altro gesto (secondo dito): nessun clic.
    func cancelled()
}

/// Il dito sposta il puntatore; tocco = clic; tieni premuto e sposta = trascinamento.
final class TrackpadInterpreter: TouchInterpreter {
    private static let holdDelay = 0.4, slop: CGFloat = 6

    private let pointer: PointerController
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private var hold: DispatchWorkItem?
    private var start = CGPoint.zero, last = CGPoint.zero
    private var lastTime: TimeInterval = 0
    private var hasMoved = false, isDragging = false

    init(pointer: PointerController) { self.pointer = pointer }

    func began(at point: CGPoint) {
        (start, last, lastTime, hasMoved, isDragging) = (point, point, 0, false, false)
        pointer.stopCoasting()
        haptic.prepare()
        let work = DispatchWorkItem { [weak self] in self?.beginDrag() }
        hold = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdDelay, execute: work)
    }

    func moved(to point: CGPoint, time: TimeInterval) {
        if !hasMoved, !isDragging {
            guard hypot(point.x - start.x, point.y - start.y) > Self.slop else { return }
            hasMoved = true
            hold?.cancel()
            (last, lastTime) = (point, time)   // il margine iniziale non fa scattare il puntatore
            return
        }
        let delta = CGPoint(x: point.x - last.x, y: point.y - last.y)
        let elapsed = lastTime > 0 ? max(time - lastTime, 0.004) : 0.016
        (last, lastTime) = (point, time)
        pointer.move(by: delta, velocity: hypot(delta.x, delta.y) / elapsed, pressed: isDragging)
    }

    func ended() {
        hold?.cancel()
        if isDragging { pointer.post(.ended) } else if !hasMoved { pointer.click() }
        isDragging = false
    }

    func cancelled() {
        hold?.cancel()
        if isDragging { pointer.post(.ended) }
        isDragging = false
    }

    private func beginDrag() {
        isDragging = true
        haptic.impactOccurred()   // si sente che l'oggetto è "agganciato"
        pointer.post(.began)
    }
}

/// Si clicca e si trascina nel punto toccato.
final class DirectInterpreter: TouchInterpreter {
    private static let doubleTapTime = 0.45, doubleTapDistance: CGFloat = 32

    private let pointer: PointerController
    private var start: DispatchWorkItem?       // il clic parte dopo 50 ms: se arriva un 2° dito è un altro gesto
    private var isDown = false
    private var lastPoint = CGPoint.zero
    private var lastTap = (time: Date.distantPast, point: CGPoint.zero)

    init(pointer: PointerController) { self.pointer = pointer }

    func began(at point: CGPoint) {
        // Il secondo tocco di un doppio clic cade sempre un po' più in là: vale il punto del primo.
        let isDouble = Date().timeIntervalSince(lastTap.time) < Self.doubleTapTime
            && hypot(point.x - lastTap.point.x, point.y - lastTap.point.y) < Self.doubleTapDistance
        lastPoint = isDouble ? lastTap.point : point
        lastTap = (Date(), lastPoint)
        let work = DispatchWorkItem { [weak self] in self?.press() }
        start = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    func moved(to point: CGPoint, time: TimeInterval) {
        guard hypot(point.x - lastPoint.x, point.y - lastPoint.y) > 2 else { return }
        lastPoint = point
        guard isDown else { return }
        pointer.move(to: point)
        pointer.post(.moved)
    }

    func ended() { press(); release() }   // tocco veloce: giù e su insieme
    func cancelled() { start?.cancel(); release() }

    private func press() {
        start?.cancel()
        guard !isDown else { return }
        isDown = true
        pointer.move(to: lastPoint)
        pointer.post(.began)
    }

    private func release() {
        guard isDown else { return }
        isDown = false
        pointer.post(.ended)
    }
}
