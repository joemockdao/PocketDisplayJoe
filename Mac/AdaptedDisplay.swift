import CoreGraphics

/// Controllo remoto a tutto schermo: un display virtuale con le misure del dispositivo diventa il principale
/// e i monitor fisici lo duplicano. Così il desktop riempie lo schermo di chi guarda, in risoluzione Retina.
/// `restore()` rimette tutto com'era; se l'app si chiude all'improvviso ci pensa macOS (`forAppOnly`).
final class AdaptedDisplay: DisplaySource {
    private let virtual: VirtualDisplay
    private var mirrored: [CGDirectDisplayID] = []

    init(_ virtual: VirtualDisplay) { self.virtual = virtual }

    var id: CGDirectDisplayID { virtual.id }
    var streamSize: PixelSize { virtual.streamSize }
    var isStale: Bool { CGDisplayIsActive(id) == 0 }

    func prepare() async {
        await virtual.prepare()
        mirrored = Self.physicalDisplays()
        Self.mirror(mirrored, onto: id)
        for _ in 0..<20 where CGMainDisplayID() != id { try? await Task.sleep(for: .milliseconds(100)) }
        await virtual.prepare()   // il cambio di disposizione può far tornare il display al modo non Retina
    }

    func restore() {
        Self.mirror(mirrored, onto: kCGNullDirectDisplay)
        mirrored = []
    }

    private static func physicalDisplays() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count)
        return ids.prefix(Int(count)).filter { CGDisplayVendorNumber($0) != VirtualDisplay.vendor }
    }

    private static func mirror(_ displays: [CGDirectDisplayID], onto master: CGDirectDisplayID) {
        guard !displays.isEmpty else { return }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return }
        for display in displays { CGConfigureDisplayMirrorOfDisplay(config, display, master) }
        CGCompleteDisplayConfiguration(config, .forAppOnly)
    }
}
