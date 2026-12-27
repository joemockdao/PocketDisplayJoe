import CoreGraphics
import Foundation

/// Schermo da trasmettere. Le due modalità dell'app differiscono solo per la sorgente:
/// un display virtuale (secondo schermo) o quello principale (controllo remoto).
protocol DisplaySource: AnyObject {
    var id: CGDirectDisplayID { get }
    /// Rettangolo del display nello spazio globale (punti).
    var bounds: CGRect { get }
    /// Dimensioni del video in pixel.
    var streamSize: PixelSize { get }
    /// Vero se il display è cambiato (risoluzione, monitor principale): la sessione va riaperta.
    var isStale: Bool { get }
    func prepare() async
    /// Fine sessione: annulla le modifiche alla disposizione degli schermi.
    func restore()
}

extension DisplaySource {
    var bounds: CGRect { CGDisplayBounds(id) }
    var isStale: Bool { false }
    func prepare() async {}
    func restore() {}
}

struct PixelSize: Equatable {
    var width: Int
    var height: Int

    /// Dimensioni pari, richieste dagli encoder 4:2:0.
    var even: PixelSize { PixelSize(width: width & ~1, height: height & ~1) }

    /// Ridotto per entrare in `box` mantenendo le proporzioni; mai ingrandito.
    func fitted(in box: PixelSize) -> PixelSize {
        guard width > 0, height > 0, box.width > 0, box.height > 0 else { return even }
        let scale = min(1, Double(box.width) / Double(width), Double(box.height) / Double(height))
        return PixelSize(width: Int((Double(width) * scale).rounded()), height: Int((Double(height) * scale).rounded())).even
    }
}

/// Lo schermo principale del Mac, così com'è.
final class MainDisplay: DisplaySource {
    let id = CGMainDisplayID()
    let streamSize: PixelSize
    private let nativeSize: PixelSize

    /// `box`: pixel dello schermo di chi guarda; inviarne di più sarebbe banda sprecata.
    init(fitting box: PixelSize) {
        nativeSize = Self.pixels(of: id)
        streamSize = nativeSize.fitted(in: box)
    }

    var isStale: Bool { CGMainDisplayID() != id || Self.pixels(of: id) != nativeSize }

    private static func pixels(of id: CGDirectDisplayID) -> PixelSize {
        guard let mode = CGDisplayCopyDisplayMode(id) else { return PixelSize(width: CGDisplayPixelsWide(id), height: CGDisplayPixelsHigh(id)) }
        return PixelSize(width: mode.pixelWidth, height: mode.pixelHeight)
    }
}
