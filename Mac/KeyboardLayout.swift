import Carbon

/// Trova il tasto che produce un carattere nel layout attivo: serve per le scorciatoie (⌘C) scritte
/// dalla tastiera su schermo, che invia caratteri e non tasti.
enum KeyboardLayout {
    @MainActor
    static func keyCode(for character: Character) -> CGKeyCode? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        let wanted = character.lowercased()
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<CGKeyCode(128)).first { Self.character(of: $0, in: layout) == wanted }
        }
    }

    private static func character(of code: CGKeyCode, in layout: UnsafePointer<UCKeyboardLayout>) -> String? {
        var deadKeys: UInt32 = 0
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                                    OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, buffer.count, &length, &buffer)
        return status == noErr && length > 0 ? String(utf16CodeUnits: buffer, count: length) : nil
    }
}
