import SwiftUI
import UIKit

/// Superficie video + input. Un dito va all'interprete della modalità scelta; due dita = scorrimento, zoom o clic destro.
/// Funzionano anche mouse, trackpad e tastiera collegati al dispositivo.
final class ScreenView: UIView {
    var onScreenSize: ((CGSize) -> Void)?
    /// Presente solo nel controllo remoto.
    var keyboard: RemoteKeyboard?

    private let videoLayer: CALayer
    private let cursorLayer = CursorLayer()
    private let pointer: PointerController
    private let trackpad: TrackpadInterpreter
    private let direct: DirectInterpreter
    private var active: TouchInterpreter?      // chi sta seguendo il dito in questo momento
    private var isGesture = false              // più dita sullo schermo: nessun clic finché non si alzano tutte
    private var videoSize = CGSize.zero
    private var isRemote = false
    private let hiddenKeyboard = UIView()      // al posto della tastiera su schermo quando non serve
    private var showsKeyboard = false
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
    private var pinchCenter = CGPoint.zero

    init(videoLayer: CALayer, pointer: PointerController) {
        self.videoLayer = videoLayer
        self.pointer = pointer
        trackpad = TrackpadInterpreter(pointer: pointer)
        direct = DirectInterpreter(pointer: pointer)
        super.init(frame: .zero)
        backgroundColor = .black
        clipsToBounds = true
        layer.addSublayer(videoLayer)
        layer.addSublayer(cursorLayer)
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

        addGestureRecognizer(pinch)
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered)))
        addInteraction(UIPointerInteraction(delegate: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        pointer.layout(bounds: bounds.size, video: videoSize, fillsWidth: showsKeyboard)
        refresh()
        let scale = window?.screen.nativeScale ?? UIScreen.main.nativeScale
        guard let window else { return }
        let width = window.bounds.width - window.safeAreaInsets.left - window.safeAreaInsets.right   // esclude solo notch/Dynamic Island
        onScreenSize?(CGSize(width: width * scale, height: window.bounds.height * scale))
    }

    /// Allinea la vista allo stato: inquadratura, puntatore e tastiera.
    func update(video: CGSize?, keyboard: RemoteKeyboard?) {
        videoSize = video ?? .zero
        isRemote = keyboard != nil
        pinch.isEnabled = isRemote
        self.keyboard = keyboard
        if keyboard == nil { if isFirstResponder { resignFirstResponder() } } else if !isFirstResponder { becomeFirstResponder() }
        let wantsKeyboard = keyboard?.isOnScreen ?? false
        if showsKeyboard != wantsKeyboard {
            showsKeyboard = wantsKeyboard
            reloadInputViews()
        }
        pointer.layout(bounds: bounds.size, video: videoSize, fillsWidth: showsKeyboard)
        refresh()
    }

    private func refresh() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let frame = pointer.viewport.frame
        videoLayer.frame = frame
        cursorLayer.isHidden = !isRemote || videoSize == .zero
        cursorLayer.show(pointer.shape, at: pointer.viewport.position(of: pointer.position), videoFrame: frame)
        CATransaction.commit()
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

    // MARK: Un dito

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        if event?.buttonMask.contains(.secondary) == true {
            isGesture = true
            pointer.move(to: point)
            return pointer.post(.secondaryClick)
        }
        guard activeTouches(event) == 1 else { return stopFollowing() }
        let isMouse = touch.type == .indirectPointer
        active = isRemote && !isMouse && pointer.mode == .trackpad ? trackpad : direct
        active?.began(at: point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isGesture, let touch = touches.first else { return }
        for step in event?.coalescedTouches(for: touch) ?? [touch] { active?.moved(to: step.location(in: self), time: step.timestamp) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if !isGesture { active?.ended() }
        finish(event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        stopFollowing()
        finish(event)
    }

    private func stopFollowing() {
        isGesture = true
        active?.cancelled()
        active = nil
    }

    private func finish(_ event: UIEvent?) { if activeTouches(event) == 0 { isGesture = false; active = nil } }

    private func activeTouches(_ event: UIEvent?) -> Int {
        event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0
    }

    // MARK: Due dita

    /// Nel tocco diretto si agisce dove sono le dita; in modalità trackpad, dove si trova il puntatore.
    private func aim(at point: CGPoint) { if !isRemote || pointer.mode == .direct { pointer.move(to: point) } }

    @objc private func scrolled(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began: aim(at: pan.location(in: self))
        case .changed:
            pointer.scroll(by: pan.translation(in: self))
            pan.setTranslation(.zero, in: self)
        case .ended: pointer.coast(from: pan.velocity(in: self))
        default: break
        }
    }

    @objc private func secondaryTapped(_ tap: UITapGestureRecognizer) {
        aim(at: tap.location(in: self))
        pointer.post(.secondaryClick)
    }

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        let center = pinch.location(in: self)
        if pinch.state == .changed, pinch.numberOfTouches == 2 {
            pointer.zoom(by: pinch.scale, around: center, pan: CGPoint(x: center.x - pinchCenter.x, y: center.y - pinchCenter.y))
        }
        pinchCenter = center
        pinch.scale = 1
    }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        guard hover.state == .began || hover.state == .changed, active == nil else { return }
        pointer.move(to: hover.location(in: self))
        pointer.post(.hover)
    }

    // MARK: Tastiera

    override var canBecomeFirstResponder: Bool { keyboard != nil }
    override var inputView: UIView? { showsKeyboard ? nil : hiddenKeyboard }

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
        isRemote ? .hidden() : nil
    }
}

struct ScreenViewRepresentable: UIViewRepresentable {
    let player: StreamPlayer
    let pointer: PointerController
    let keyboard: RemoteKeyboard?

    func makeUIView(context: Context) -> ScreenView {
        let view = ScreenView(videoLayer: player.sink.layer, pointer: pointer)
        view.onScreenSize = { player.screenSizeChanged($0) }
        if UserDefaults.standard.bool(forKey: "showStats") { view.showStats(from: player.sink) }
        return view
    }

    func updateUIView(_ view: ScreenView, context: Context) {
        _ = (pointer.viewport, pointer.position, pointer.shape)   // ridisegna quando cambiano
        view.update(video: player.config.map { CGSize(width: $0.width, height: $0.height) }, keyboard: keyboard)
    }
}
