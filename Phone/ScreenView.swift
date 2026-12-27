import AVFoundation
import SwiftUI
import UIKit

/// Superficie video + input. Un dito = mouse, due dita = scroll, tocco con due dita = clic destro;
/// funzionano anche mouse, trackpad e tastiera collegati all'iPad.
final class ScreenView: UIView {
    var onTouch: ((Touch) -> Void)?
    var onResize: ((CGSize) -> Void)?
    /// Dimensioni del video: servono a escludere le bande nere dalle coordinate.
    var videoSize: CGSize?
    /// Presente solo nel controllo remoto.
    var keyboard: RemoteKeyboard?

    private let videoLayer: CALayer
    private var beginTask: DispatchWorkItem?   // il "mouse down" parte dopo 50 ms: se arriva un 2° dito è un altro gesto
    private var isDown = false
    private var isGesture = false              // più dita sullo schermo: nessun clic finché non si alzano tutte
    private var lastPoint = CGPoint.zero
    private let hiddenKeyboard = UIView()      // al posto della tastiera su schermo quando non serve
    fileprivate var showsKeyboard = false

    init(videoLayer: CALayer) {
        self.videoLayer = videoLayer
        super.init(frame: .zero)
        backgroundColor = .black
        layer.addSublayer(videoLayer)
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction   // con VoiceOver i gesti arrivano comunque al Mac
        accessibilityLabel = String(localized: "remote.screen")
        accessibilityIdentifier = "mac-screen"

        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrolled))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2
        scroll.allowedScrollTypesMask = .all
        addGestureRecognizer(scroll)

        let secondary = UITapGestureRecognizer(target: self, action: #selector(secondaryTapped))
        secondary.numberOfTouchesRequired = 2
        addGestureRecognizer(secondary)

        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered)))
        addInteraction(UIPointerInteraction(delegate: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
        let scale = window?.screen.nativeScale ?? UIScreen.main.nativeScale
        onResize?(CGSize(width: bounds.width * scale, height: bounds.height * scale))
    }

    /// Diagnostica: mostra le statistiche di ricezione in alto (avvio con `-showStats YES`).
    func showStats(from sink: VideoSink) {
        let label = UILabel()
        label.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        label.textColor = .yellow
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.frame = CGRect(x: 80, y: 8, width: 520, height: 22)
        label.autoresizingMask = [.flexibleBottomMargin]
        addSubview(label)
        sink.onStats = { label.text = " " + $0 }
    }

    // MARK: Puntatore

    private func send(_ phase: Touch.Phase, at point: CGPoint, delta: CGPoint = .zero) {
        let area = videoSize.map { AVMakeRect(aspectRatio: $0, insideRect: bounds) } ?? bounds
        guard area.width > 0, area.height > 0 else { return }
        onTouch?(Touch(phase: phase,
                       x: Float(min(max((point.x - area.minX) / area.width, 0), 1)),
                       y: Float(min(max((point.y - area.minY) / area.height, 0), 1)),
                       dx: Float(delta.x), dy: Float(delta.y)))
    }

    private func beginNow() {
        beginTask?.cancel(); beginTask = nil
        guard !isDown else { return }
        isDown = true
        send(.began, at: lastPoint)
    }

    private func endNow() {
        beginTask?.cancel(); beginTask = nil
        if isDown { send(.ended, at: lastPoint); isDown = false }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastPoint = touches.first?.location(in: self) ?? .zero
        if event?.buttonMask.contains(.secondary) == true { isGesture = true; return send(.secondaryClick, at: lastPoint) }
        if activeTouches(event) > 1 { isGesture = true; return endNow() }
        if touches.first?.type == .indirectPointer { return beginNow() }   // mouse: nessuna ambiguità, clic immediato
        let work = DispatchWorkItem { [weak self] in self?.beginNow() }
        beginTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isGesture, let touch = touches.first else { return }
        lastPoint = touch.location(in: self)
        if isDown { send(.moved, at: lastPoint) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if !isGesture { beginNow(); endNow() }   // tap veloce: down+up
        finish(event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endNow()
        finish(event)
    }

    private func finish(_ event: UIEvent?) { if activeTouches(event) == 0 { isGesture = false } }

    private func activeTouches(_ event: UIEvent?) -> Int {
        event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0
    }

    @objc private func scrolled(_ pan: UIPanGestureRecognizer) {
        guard pan.state == .changed else { return }
        let delta = pan.translation(in: self)
        pan.setTranslation(.zero, in: self)
        send(.scroll, at: pan.location(in: self), delta: delta)
    }

    @objc private func secondaryTapped(_ tap: UITapGestureRecognizer) { send(.secondaryClick, at: tap.location(in: self)) }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        if hover.state == .began || hover.state == .changed, !isDown { send(.hover, at: hover.location(in: self)) }
    }

    // MARK: Tastiera

    override var canBecomeFirstResponder: Bool { keyboard != nil }
    override var inputView: UIView? { showsKeyboard ? nil : hiddenKeyboard }

    /// Collega o scollega la tastiera; quella su schermo compare solo su richiesta, quella fisica funziona sempre.
    func update(keyboard: RemoteKeyboard?, isOnScreen: Bool) {
        self.keyboard = keyboard
        if keyboard == nil { if isFirstResponder { resignFirstResponder() } } else if !isFirstResponder { becomeFirstResponder() }
        guard showsKeyboard != isOnScreen else { return }
        showsKeyboard = isOnScreen
        reloadInputViews()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let keyboard else { return super.pressesBegan(presses, with: event) }
        presses.compactMap(\.key).forEach { keyboard.press(UInt16($0.keyCode.rawValue)) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let keyboard else { return super.pressesEnded(presses, with: event) }
        presses.compactMap(\.key).forEach { keyboard.release(UInt16($0.keyCode.rawValue)) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { pressesEnded(presses, with: event) }
}

extension ScreenView: UIKeyInput {
    var hasText: Bool { true }   // altrimenti il tasto cancella non si ripete
    func insertText(_ text: String) { keyboard?.type(text) }
    func deleteBackward() { keyboard?.tap(.delete) }

    // Il testo arriva al Mac così com'è: niente correzioni del dispositivo.
    var autocorrectionType: UITextAutocorrectionType { get { .no } set {} }
    var autocapitalizationType: UITextAutocapitalizationType { get { .none } set {} }
    var spellCheckingType: UITextSpellCheckingType { get { .no } set {} }
    var smartQuotesType: UITextSmartQuotesType { get { .no } set {} }
    var smartDashesType: UITextSmartDashesType { get { .no } set {} }
}

extension ScreenView: UIPointerInteractionDelegate {
    /// Sul video si vede già il puntatore del Mac: quello dell'iPad sarebbe un doppione.
    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        videoSize == nil ? nil : .hidden()
    }
}

struct ScreenViewRepresentable: UIViewRepresentable {
    let player: StreamPlayer
    let keyboard: RemoteKeyboard?

    func makeUIView(context: Context) -> ScreenView {
        let view = ScreenView(videoLayer: player.sink.layer)
        view.onTouch = { player.send(.touch($0)) }
        view.onResize = { player.viewSizeChanged($0) }
        if UserDefaults.standard.bool(forKey: "showStats") { view.showStats(from: player.sink) }
        return view
    }

    func updateUIView(_ view: ScreenView, context: Context) {
        view.videoSize = player.config.map { CGSize(width: $0.width, height: $0.height) }
        view.update(keyboard: keyboard, isOnScreen: keyboard?.isOnScreen ?? false)
    }
}
