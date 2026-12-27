import AppKit

/// Osserva il puntatore del Mac e ne comunica posizione e forma: a disegnarlo è il dispositivo,
/// così non soffre il ritardo del video.
@MainActor
final class CursorMonitor {
    private let bounds: () -> CGRect
    private let send: (Message) -> Void
    private var lastPosition = CGPoint(x: -1, y: -1)
    private var lastImage: Data?

    init(bounds: @escaping () -> CGRect, send: @escaping (Message) -> Void) {
        self.bounds = bounds
        self.send = send
    }

    func run() async {
        var tick = 0
        while !Task.isCancelled {
            report(checkingShape: tick % 3 == 0)   // la forma cambia di rado e costa di più
            tick += 1
            try? await Task.sleep(for: .milliseconds(33))
        }
    }

    private func report(checkingShape: Bool) {
        let area = bounds()
        guard area.width > 0, area.height > 0, let location = CGEvent(source: nil)?.location else { return }
        let position = CGPoint(x: (location.x - area.minX) / area.width, y: (location.y - area.minY) / area.height)
        let shape = checkingShape ? changedShape(in: area) : nil
        guard shape != nil || position != lastPosition else { return }
        lastPosition = position
        send(.cursor(Cursor(x: Float(position.x), y: Float(position.y), shape: shape)))
    }

    private func changedShape(in area: CGRect) -> Cursor.Shape? {
        guard let cursor = NSCursor.currentSystem, let tiff = cursor.image.tiffRepresentation, tiff != lastImage,
              let png = Self.sharpest(tiff)?.representation(using: .png, properties: [:]) else { return nil }
        lastImage = tiff
        let size = cursor.image.size
        guard size.width > 0, size.height > 0 else { return nil }
        return Cursor.Shape(width: Float(size.width / area.width), height: Float(size.height / area.height),
                            hotX: Float(cursor.hotSpot.x / size.width), hotY: Float(cursor.hotSpot.y / size.height), png: png)
    }

    /// L'immagine contiene più risoluzioni: serve quella adatta a uno schermo Retina, non la più grande in assoluto.
    private static func sharpest(_ tiff: Data) -> NSBitmapImageRep? {
        let all = NSBitmapImageRep.imageReps(with: tiff).compactMap { $0 as? NSBitmapImageRep }.sorted { $0.pixelsWide < $1.pixelsWide }
        return all.last { $0.pixelsWide <= 256 } ?? all.first
    }
}
