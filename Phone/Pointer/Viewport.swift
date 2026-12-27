import CoreGraphics

/// Quale parte del video si vede e quanto è ingrandita. Le posizioni sul Mac sono normalizzate (0…1).
struct Viewport: Equatable {
    static let zoomRange: ClosedRange<CGFloat> = 1...5

    var bounds = CGSize.zero { didSet { clampFocus() } }
    var video = CGSize.zero { didSet { clampFocus() } }
    /// Con la tastiera aperta resta poco spazio: il video occupa tutta la larghezza e scorre in verticale.
    var fillsWidth = false { didSet { clampFocus() } }
    private(set) var zoom: CGFloat = 1
    /// Punto del Mac al centro della vista.
    private(set) var focus = CGPoint(x: 0.5, y: 0.5)

    /// Rettangolo del video nella vista.
    var frame: CGRect {
        guard video.width > 0, video.height > 0, bounds.width > 0, bounds.height > 0 else { return CGRect(origin: .zero, size: bounds) }
        let fit = min(bounds.width / video.width, bounds.height / video.height)
        let scale = (fillsWidth ? bounds.width / video.width : fit) * zoom
        let size = CGSize(width: video.width * scale, height: video.height * scale)
        return CGRect(x: bounds.width / 2 - focus.x * size.width, y: bounds.height / 2 - focus.y * size.height, width: size.width, height: size.height)
    }

    func normalized(_ point: CGPoint) -> CGPoint {
        let frame = frame
        guard frame.width > 0, frame.height > 0 else { return .zero }
        return CGPoint(x: ((point.x - frame.minX) / frame.width).clamped(to: 0...1), y: ((point.y - frame.minY) / frame.height).clamped(to: 0...1))
    }

    func position(of point: CGPoint) -> CGPoint {
        let frame = frame
        return CGPoint(x: frame.minX + point.x * frame.width, y: frame.minY + point.y * frame.height)
    }

    /// Ingrandisce tenendo fermo sotto le dita il punto `anchor`.
    mutating func zoom(by factor: CGFloat, around anchor: CGPoint) {
        let target = normalized(anchor)
        zoom = (zoom * factor).clamped(to: Self.zoomRange)
        let moved = position(of: target)
        pan(by: CGPoint(x: anchor.x - moved.x, y: anchor.y - moved.y))
    }

    mutating func pan(by delta: CGPoint) {
        let size = frame.size
        guard size.width > 0, size.height > 0 else { return }
        focus = CGPoint(x: focus.x - delta.x / size.width, y: focus.y - delta.y / size.height)
        clampFocus()
    }

    /// Scorre quanto basta perché il punto stia lontano dai bordi della vista.
    mutating func reveal(_ point: CGPoint) {
        let position = position(of: point)
        let (dx, dy) = (bounds.width * 0.25, bounds.height * 0.25)
        pan(by: CGPoint(x: position.x.clamped(to: dx...(bounds.width - dx)) - position.x, y: position.y.clamped(to: dy...(bounds.height - dy)) - position.y))
    }

    mutating func reset() { zoom = 1; focus = CGPoint(x: 0.5, y: 0.5); clampFocus() }

    /// Mai vuoto oltre i bordi del video; se il video è più piccolo della vista resta centrato.
    private mutating func clampFocus() {
        func limit(_ value: CGFloat, view: CGFloat, content: CGFloat) -> CGFloat {
            guard content > view, content > 0 else { return 0.5 }
            let half = view / content / 2
            return value.clamped(to: half...(1 - half))
        }
        let size = frame.size
        focus = CGPoint(x: limit(focus.x, view: bounds.width, content: size.width), y: limit(focus.y, view: bounds.height, content: size.height))
    }
}

/// Velocità del puntatore in modalità trackpad: lento = preciso, veloce = attraversa lo schermo.
enum PointerSpeed {
    /// `velocity` in punti al secondo; il risultato moltiplica lo spostamento del dito.
    static func gain(velocity: CGFloat) -> CGFloat { 0.9 + 1.9 * ((velocity - 60) / 740).clamped(to: 0...1) }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
