import CoreGraphics

/// Punto d'ingresso dell'input remoto: puntatore e tastiera condividono i modificatori (⌘-clic, ⇧-clic…).
@MainActor
final class InputInjector {
    private let pointer: PointerInjector
    private let keyboard: KeyboardInjector?

    /// `allowsKeyboard`: solo nel controllo remoto; un secondo schermo può usare soltanto il puntatore.
    init(allowsKeyboard: Bool, bounds: @escaping () -> CGRect) {
        pointer = PointerInjector(bounds: bounds)
        keyboard = allowsKeyboard ? KeyboardInjector() : nil
    }

    func handle(_ message: Message) {
        switch message {
        case .touch(let touch): pointer.handle(touch, flags: keyboard?.flags ?? [])
        case .key(let key): keyboard?.press(key)
        case .text(let text): keyboard?.type(text)
        default: break
        }
    }

    func releaseAll() {
        pointer.releaseAll()
        keyboard?.releaseAll()
    }
}
