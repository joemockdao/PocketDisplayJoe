// Finto dispositivo per provare il controllo remoto da capo a fondo (non fa parte delle app).
// Build: swiftc -O Shared/{ByteCoding,Wire,Link,Pairing,Dialer,Tailscale}.swift Tools/fakeremote/*.swift -o fakeremote
// Uso:   ./fakeremote [porta]   poi avvia l'app Mac con `-tcpHost 127.0.0.1 -remoteEnabled YES`.
// Clic e tasti sono diretti a una finestra di prova propria: ogni passo si ferma se non è lei in primo piano.
// `porta`: porta alternativa del Mac su 127.0.0.1, per passare da un proxy che rallenta la rete.
import AppKit
import Network
import os

// MARK: Finestra di prova

final class Probe: NSTextView {
    var events: [String] = []
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func rightMouseDown(with event: NSEvent) { events.append("right") }
    override func scrollWheel(with event: NSEvent) { events.append("scroll") }
    override func mouseDown(with event: NSEvent) {
        events.append("down\(event.clickCount)\(event.modifierFlags.contains(.command) ? "cmd" : "")")
        window?.makeFirstResponder(self)
    }
    override func mouseDragged(with event: NSEvent) { events.append("drag") }
    override func mouseUp(with event: NSEvent) { events.append("up") }
    override func keyDown(with event: NSEvent) {
        if event.isARepeat { events.append("repeat") }
        super.keyDown(with: event)
    }
}

setlinebuf(stdout)
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let menu = NSMenu(), editItem = NSMenuItem(), edit = NSMenu(title: "Edit")
edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
editItem.submenu = edit
menu.addItem(NSMenuItem()); menu.addItem(editItem)
app.mainMenu = menu
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
let probe = Probe(frame: window.contentLayoutRect)
probe.font = .systemFont(ofSize: 28)
window.title = "fakeremote"
window.contentView = probe
window.level = .floating
window.center()
window.makeKeyAndOrderFront(nil)

// MARK: Utilità

struct Seen { var config: StreamConfig?; var frames: [(at: Double, bytes: Int, key: Bool)] = []; var end: EndReason?; var cursors: [Cursor] = []; var closed = false }
let seen = OSAllocatedUnfairLock(initialState: Seen())
var failures = 0
/// `SHARPNESS=1`: misura solo la nitidezza del testo.
let sharpness = ProcessInfo.processInfo.environment["SHARPNESS"] == "1" ? Sharpness() : nil
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
@MainActor func check(_ ok: Bool, _ what: String) { print(ok ? "PASS" : "FAIL", what); if !ok { failures += 1 } }
@MainActor func finish() -> Never { print(failures == 0 ? "TUTTO OK" : "\(failures) FALLITI"); exit(failures == 0 ? 0 : 1) }
func wait(_ seconds: Double, until done: () -> Bool) async -> Bool {
    let limit = now() + seconds
    while !done() { if now() > limit { return false }; await pause(0.02) }
    return true
}

/// `ADAPTS=1`: chiede al Mac uno schermo con le misure di un iPad Pro 12.9".
let adapts = ProcessInfo.processInfo.environment["ADAPTS"] == "1"
let physicalMode = CGDisplayCopyDisplayMode(CGMainDisplayID())!
let device = UUID(uuidString: "FA4E0000-0000-4000-8000-000000000001")!   // fisso: non riempie l'elenco del Mac di dispositivi finti
func hello(_ purpose: Purpose) -> Message {
    .hello(Hello(width: 2732, height: 2048, supportsHEVC: true, id: device, name: "fakeremote", purpose: purpose, adaptsDisplay: adapts))
}

/// Come l'app vera: chiede l'abbinamento e aspetta il Mac sulla porta del cavo.
func pair() async throws -> PairedMac {
    let parameters = Link.tcp()
    parameters.allowLocalEndpointReuse = true
    let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: Wire.port)!)
    defer { listener.cancel() }
    let links = AsyncStream<Link> { stream in
        listener.newConnectionHandler = { stream.yield(Link($0)) }
        listener.start(queue: .main)
    }
    for await link in links {
        try await link.start()
        link.send(hello(.pair))
        while let message = try? await link.receive() { if case .pair(let mac) = message { link.cancel(); return mac } }
    }
    throw CancellationError()
}

func open(_ mac: PairedMac, _ addresses: [String], port: UInt16) async throws -> Link {
    seen.withLock { $0 = Seen() }
    let link = try await Dialer.connect(to: addresses, port: port, key: mac.key)
    Task {
        while let message = try? await link.receive() {
            seen.withLock {
                switch message {
                case .parameterSets(let sets): sharpness?.setParameterSets(sets)
                case .config(let c): $0.config = c
                case .frame(let d, let key, let time): link.send(.ack(time)); sharpness?.decode(d); $0.frames.append((now(), d.count, key))
                case .end(let reason): $0.end = reason
                case .cursor(let cursor): $0.cursors.append(cursor)
                default: break
                }
            }
        }
        seen.withLock { $0.closed = true }
    }
    link.send(hello(.control))
    return link
}

/// Posizione normalizzata sullo schermo di un punto della finestra di prova (0…1).
@MainActor func spot(_ x: CGFloat, _ y: CGFloat) -> (Float, Float) {
    let p = window.convertPoint(toScreen: NSPoint(x: probe.bounds.width * x, y: probe.bounds.height * y))
    let screen = NSScreen.screens[0].frame
    return (Float(p.x / screen.width), Float(1 - p.y / screen.height))
}

// MARK: Prove

@MainActor func run() async throws {
    let proxy = CommandLine.arguments.dropFirst().first.flatMap(UInt16.init)
    print("in attesa del Mac su :\(Wire.port) …")
    let mac = try await pair()
    check(!mac.addresses.isEmpty, "abbinato con \(mac.name): \(mac.addresses)")
    await pause(1)

    let addresses = proxy == nil ? [mac.addresses.first ?? ""] : ["127.0.0.1"], port = proxy ?? Wire.remotePort
    var link = try await open(mac, addresses, port: port)
    print("collegato a \(link.remoteEndpoint)")
    _ = await wait(10) { seen.withLock { !$0.frames.isEmpty || $0.end != nil || $0.closed } }
    let first = seen.withLock { $0 }
    if let end = first.end { check(false, "il Mac ha chiuso: \(end)"); finish() }
    let mode = CGDisplayCopyDisplayMode(CGMainDisplayID())!
    check(first.config?.width == mode.pixelWidth && first.config?.height == mode.pixelHeight, "video dello schermo principale \(first.config.map { "\($0.codec) \($0.width)x\($0.height)" } ?? "-")")
    if adapts {
        check(mode.pixelWidth == 2732 && mode.pixelHeight == 2048 && mode.width == 1366, "il Mac ha adottato lo schermo del dispositivo, Retina (\(mode.width)x\(mode.height) pt)")
        await pause(1); window.center(); await pause(0.5)
    }
    check(first.frames.first?.key == true, "il primo frame è un keyframe")

    if let sharpness {
        probe.font = .systemFont(ofSize: 12)
        let screen = NSScreen.screens[0].frame, content = window.convertToScreen(probe.frame)
        let area = CGRect(x: content.minX, y: screen.height - content.maxY, width: content.width, height: content.height).insetBy(dx: 8, dy: 8)
        let words = "Il testo piccolo deve restare nitido anche dopo uno scorrimento veloce 0123456789 ".split(separator: " ")
        for step in 0..<180 {   // 3 secondi di testo che cambia di continuo, come durante uno scorrimento
            probe.string = (0..<420).map { String(words[($0 * 7 + step) % words.count]) }.joined(separator: " ")
            probe.textColor = step % 2 == 0 ? .labelColor : .systemBlue
            await pause(1.0 / 60)
        }
        probe.textColor = .labelColor
        await pause(0.12)
        let early = sharpness.psnr(in: area)
        await pause(2)
        let settled = sharpness.psnr(in: area)
        check(settled > 38, String(format: "nitidezza del testo: %.1f dB appena fermo, %.1f dB dopo 2 s", early, settled))
        finish()
    }

    func touch(_ phase: Touch.Phase, _ x: CGFloat, _ y: CGFloat, dy: Float = 0) {
        let (sx, sy) = spot(x, y)
        link.send(.touch(Touch(phase: phase, x: sx, y: sy, dy: dy)))
    }
    func key(_ usage: UInt16, _ down: Bool) { link.send(.key(KeyPress(usage: usage, isDown: down))) }
    func press(_ usage: UInt16) { key(usage, true); key(usage, false) }
    func got(_ event: String) -> Bool { probe.events.contains(event) }
    func requireFocus() { if !(window.isKeyWindow && app.isActive && window.firstResponder === probe) { check(false, "finestra di prova non in primo piano"); finish() } }

    if proxy == nil {
        touch(.hover, 0.5, 0.5)
        await pause(0.3)
        let target = spot(0.5, 0.5), cursor = CGEvent(source: nil)!.location, bounds = CGDisplayBounds(CGMainDisplayID())
        check(abs(cursor.x - CGFloat(target.0) * bounds.width) < 2 && abs(cursor.y - CGFloat(target.1) * bounds.height) < 2, "movimento senza clic")
        check(probe.events.isEmpty, "il movimento non clicca")
        let followed = await wait(2) { seen.withLock { $0.cursors.last.map { abs($0.x - target.0) < 0.01 && abs($0.y - target.1) < 0.01 } ?? false } }
        check(followed, "il Mac comunica la posizione del puntatore")
        let shapes = seen.withLock { $0.cursors.compactMap(\.shape) }
        check(shapes.contains { NSImage(data: $0.png) != nil && $0.width > 0 }, "e la sua forma (\(shapes.count), \(shapes.last?.png.count ?? 0) B)")

        touch(.began, 0.5, 0.5); touch(.ended, 0.5, 0.5)
        let clicked = await wait(2) { got("down1") && got("up") }
        check(clicked, "clic \(probe.events)")
        touch(.began, 0.5, 0.5); touch(.ended, 0.5, 0.5)
        let double = await wait(2) { got("down2") }
        check(double, "doppio clic \(probe.events)")
        touch(.secondaryClick, 0.5, 0.5)
        let right = await wait(2) { got("right") }
        check(right, "clic destro \(probe.events)")
        touch(.scroll, 0.5, 0.5, dy: 30)
        let scrolled = await wait(2) { got("scroll") }
        check(scrolled, "scorrimento")
        await pause(0.5)

        requireFocus()
        link.send(.text("perché €👍 ")); press(0x04); key(0xE1, true); press(0x05); key(0xE1, false)   // a, ⇧b
        let typed = await wait(2) { probe.string == "perché €👍 aB" }
        check(typed, "testo, accenti, emoji, maiuscole: «\(probe.string)»")
        key(0xE3, true); link.send(.text("a")); key(0xE3, false)   // ⌘A da tastiera su schermo
        let selected = await wait(2) { probe.selectedRange().length == probe.string.utf16.count }
        check(selected, "scorciatoia ⌘A")
        press(0x2A)
        let erased = await wait(2) { probe.string.isEmpty }
        check(erased, "cancella")
        link.send(.text("ab")); press(0x50); link.send(.text("-"))
        let arrows = await wait(2) { probe.string == "a-b" }
        check(arrows, "frecce: «\(probe.string)»")
        link.send(.text("xxxxxxxxxx"))
        for _ in 0..<10 { key(0x2A, true); await pause(0.04) }   // ritmo del client; ⌫ perché le lettere aprono il menu degli accenti
        key(0x2A, false)
        let repeated = await wait(2) { got("repeat") && probe.string == "a-b" }
        check(repeated, "ripetizione tasto: «\(probe.string)»")
        key(0xE3, true); touch(.began, 0.3, 0.3); touch(.ended, 0.3, 0.3); key(0xE3, false)
        let commandClick = await wait(2) { got("down1cmd") }
        check(commandClick, "⌘-clic")
    }

    // Fluidità: la finestra cambia di continuo.
    let start = now(), length = proxy == nil ? 4.0 : 20.0
    var step = 0
    while now() - start < length {
        probe.backgroundColor = NSColor(hue: CGFloat(step % 60) / 60, saturation: 0.6, brightness: 0.9, alpha: 1)
        if proxy != nil { probe.string = String((0..<900).map { _ in "abcdefghijkMNOPQRSTU#@%&".randomElement()! }) }   // difficile da comprimere
        step += 1
        await pause(1.0 / 60)
    }
    let frames = seen.withLock { $0.frames }.filter { $0.at > start && $0.at < start + length }
    let fps = Double(frames.count) / length, mbps = Double(frames.reduce(0) { $0 + $1.bytes }) * 8 / length / 1e6
    let gap = zip(frames.dropFirst(), frames).map { $0.at - $1.at }.max() ?? length
    check(fps > (proxy == nil ? 40 : 10), String(format: "%.0f fps, %.1f Mb/s, pausa massima %.0f ms", fps, mbps, gap * 1000))

    // Ritardo reale: tempo tra un cambiamento a schermo e il frame che lo mostra (il primo grande dopo la quiete).
    var delays: [Double] = []
    for _ in 0..<5 {
        await pause(0.8)
        let t = now()
        window.title = "fakeremote \(t)"; probe.backgroundColor = .init(white: .random(in: 0...1), alpha: 1)
        if await wait(3, until: { seen.withLock { $0.frames.contains { $0.at > t } } }) { delays.append(seen.withLock { $0.frames.first { $0.at > t }!.at } - t) }
    }
    check(delays.count == 5, "ritardo schermo→dispositivo: \(delays.map { "\(Int($0 * 1000))" }.joined(separator: ", ")) ms")
    if proxy != nil { finish() }

    // Caduta della rete durante un trascinamento con ⌘ premuto: nulla deve restare premuto.
    probe.events = []
    key(0xE3, true); touch(.began, 0.4, 0.4); touch(.moved, 0.5, 0.5)
    let dragging = await wait(2) { got("drag") }
    check(dragging, "trascinamento")
    link.cancel()
    let released = await wait(3) { got("up") && !CGEventSource.buttonState(.combinedSessionState, button: .left)
        && !CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand) }
    check(released, "dopo la caduta pulsante e ⌘ sono rilasciati")

    link = try await open(mac, addresses, port: port)
    let back = await wait(10) { seen.withLock { !$0.frames.isEmpty } }
    check(back, "ricollegamento")

    // Un secondo collegamento sostituisce il primo, che viene avvisato.
    let old = OSAllocatedUnfairLock(initialState: EndReason?.none)
    link.cancel(); await pause(0.5)
    let oldLink = try await Dialer.connect(to: addresses, port: port, key: mac.key)
    Task { while let m = try? await oldLink.receive() { if case .end(let r) = m { old.withLock { $0 = r } } } }
    oldLink.send(hello(.control)); await pause(1.5)
    link = try await open(mac, addresses, port: port)
    let replaced = await wait(10) { old.withLock { $0 } == .replaced && seen.withLock { !$0.frames.isEmpty } }
    check(replaced, "il nuovo collegamento sostituisce il precedente")
    link.cancel()

    let restored = await wait(6) { CGDisplayCopyDisplayMode(CGMainDisplayID()).map { $0.pixelWidth == physicalMode.pixelWidth && $0.pixelHeight == physicalMode.pixelHeight } ?? false }
    check(restored, "a fine sessione lo schermo del Mac è come prima (\(physicalMode.pixelWidth)x\(physicalMode.pixelHeight))")

    do { _ = try await Dialer.connect(to: addresses, port: port, key: .random()); check(false, "chiave sconosciuta accettata") }
    catch { check(error as? Dialer.Failure == .unauthorized, "chiave sconosciuta rifiutata") }
    finish()
}

Task { @MainActor in
    do { try await run() } catch { check(false, "\(error)"); finish() }
}
app.run()
