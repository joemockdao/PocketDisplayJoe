import CoreGraphics

/// Riproduce sul Mac i tasti e il testo del dispositivo (richiede Accessibilità).
@MainActor
final class KeyboardInjector {
    private static let modifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]
    private static let returnKey: CGKeyCode = 36, tabKey: CGKeyCode = 48

    private let source = CGEventSource(stateID: .privateState)
    private var held: Set<CGKeyCode> = []

    /// Modificatori tenuti premuti: valgono anche per i clic.
    var flags: CGEventFlags { held.compactMap(KeyMap.modifier).reduce(into: []) { $0.insert($1) } }

    func press(_ key: KeyPress) {
        guard let code = KeyMap.keyCode(for: key.usage) else { return }
        let isRepeat = held.contains(code)
        if key.isDown { held.insert(code) } else { guard held.remove(code) != nil else { return } }
        post(code, isDown: key.isDown, isRepeat: key.isDown && isRepeat)
    }

    func type(_ text: String) {
        let isShortcut = !flags.subtracting(.maskShift).isEmpty
        for character in text {
            switch character {
            case "\n", "\r", "\r\n": tap(Self.returnKey)
            case "\t": tap(Self.tabKey)
            default:
                if isShortcut { KeyboardLayout.keyCode(for: character).map(tap) } else { insert(character) }
            }
        }
    }

    func releaseAll() {
        for code in held {
            held.remove(code)
            post(code, isDown: false)
        }
    }

    private func tap(_ code: CGKeyCode) { post(code, isDown: true); post(code, isDown: false) }

    private func insert(_ character: Character) {
        let units = Array(String(character).utf16)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown)
            event?.flags = []
            event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event?.post(tap: .cghidEventTap)
        }
    }

    private func post(_ code: CGKeyCode, isDown: Bool, isRepeat: Bool = false) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: isDown) else { return }
        event.flags = event.flags.subtracting(Self.modifiers).union(flags)   // conserva i flag propri del tasto (es. frecce)
        event.setIntegerValueField(.keyboardEventAutorepeat, value: isRepeat ? 1 : 0)
        event.post(tap: .cghidEventTap)
    }
}
