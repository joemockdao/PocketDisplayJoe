import UIKit

/// Il puntatore del Mac disegnato dal dispositivo, sopra il video.
final class CursorLayer: CALayer {
    private static let minimumHeight: CGFloat = 24   // sul telefono, in scala, sarebbe quasi invisibile
    /// Freccia bianca, finché il Mac non invia la sua. Va disegnata: `cgImage` di un simbolo ignora il colore.
    private static let fallback: UIImage? = UIImage(systemName: "cursorarrow", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .bold))
        .map { symbol in
            UIGraphicsImageRenderer(size: symbol.size).image { _ in
                symbol.withTintColor(.white, renderingMode: .alwaysOriginal).draw(at: .zero)
            }
        }

    private var shape: Cursor.Shape?
    private var hotspot = CGPoint.zero

    override init() {
        super.init()
        contentsGravity = .resizeAspect
        shadowOpacity = 0.5
        shadowRadius = 2
        shadowOffset = CGSize(width: 0, height: 1)
        apply(nil)
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ new: Cursor.Shape?, at position: CGPoint, videoFrame: CGRect) {
        if new != shape { apply(new) }
        var size = CGSize(width: Self.minimumHeight, height: Self.minimumHeight)
        if let shape {
            size = CGSize(width: CGFloat(shape.width) * videoFrame.width, height: CGFloat(shape.height) * videoFrame.height)
            let enlargement = max(1, Self.minimumHeight / max(size.height, 1))
            size = CGSize(width: size.width * enlargement, height: size.height * enlargement)
        }
        frame = CGRect(x: position.x - hotspot.x * size.width, y: position.y - hotspot.y * size.height, width: size.width, height: size.height)
    }

    private func apply(_ new: Cursor.Shape?) {
        shape = new
        let image = new.flatMap { UIImage(data: $0.png) }
        contents = (image ?? Self.fallback)?.cgImage
        hotspot = new.map { CGPoint(x: CGFloat($0.hotX), y: CGFloat($0.hotY)) } ?? CGPoint(x: 0.2, y: 0.05)
    }
}
