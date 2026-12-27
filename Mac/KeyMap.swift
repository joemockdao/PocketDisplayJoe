import CoreGraphics

/// Codici USB HID (quelli che invia il dispositivo) → codici tasto di macOS.
enum KeyMap {
    static func keyCode(for usage: UInt16) -> CGKeyCode? { table[usage] }

    static func modifier(for code: CGKeyCode) -> CGEventFlags? {
        switch code {
        case 55, 54: .maskCommand
        case 56, 60: .maskShift
        case 58, 61: .maskAlternate
        case 59, 62: .maskControl
        default: nil
        }
    }

    private static let table: [UInt16: CGKeyCode] = {
        var map: [UInt16: CGKeyCode] = [:]
        func run(from first: UInt16, _ codes: [CGKeyCode]) {
            for (offset, code) in codes.enumerated() { map[first + UInt16(offset)] = code }
        }
        run(from: 0x04, [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6])   // A…Z
        run(from: 0x1E, [18, 19, 20, 21, 23, 22, 26, 28, 25, 29])                 // 1…9, 0
        run(from: 0x28, [36, 53, 51, 48, 49, 27, 24, 33, 30, 42, 42, 41, 39, 50, 43, 47, 44])   // Invio, Esc, ⌫, Tab, Spazio, - = [ ] \ # ; ' ` , . /
        run(from: 0x3A, [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]) // F1…F12
        run(from: 0x4A, [115, 116, 117, 119, 121, 124, 123, 125, 126])            // Home, Pag↑, Canc, Fine, Pag↓, → ← ↓ ↑
        run(from: 0x53, [71, 75, 67, 78, 69, 76, 83, 84, 85, 86, 87, 88, 89, 91, 92, 82, 65, 10])   // tastierino numerico, tasto ISO
        run(from: 0xE0, [59, 56, 58, 55, 62, 60, 61, 54])                         // ⌃ ⇧ ⌥ ⌘ sinistri e destri
        return map
    }()
}
