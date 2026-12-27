import Foundation
import Observation

/// Traduce tastiera su schermo, tastiera fisica e barra dei tasti in messaggi per il Mac.
/// I modificatori della barra restano "agganciati" fino al tasto successivo (⌘ e poi C = ⌘C).
@Observable
@MainActor
final class RemoteKeyboard {
    enum Modifier: UInt16, CaseIterable {
        case control = 0xE0, option = 0xE2, shift = 0xE1, command = 0xE3
        var symbol: String { "\(self)" }   // coincide con il nome SF Symbols
    }
    enum Key: UInt16, CaseIterable {
        case escape = 0x29, tab = 0x2B, left = 0x50, down = 0x51, up = 0x52, right = 0x4F, delete = 0x2A
        /// Tasti mostrati nella barra (il cancella c'è già sulla tastiera).
        static let bar: [Key] = [.escape, .tab, .left, .down, .up, .right]
        var symbol: String {
            switch self {
            case .escape: "escape"
            case .tab: "arrow.right.to.line"
            case .delete: "delete.left"
            default: "arrow.\(self)"
            }
        }
    }

    private(set) var latched: Set<Modifier> = []
    var isOnScreen = false

    @ObservationIgnored private let send: (Message) -> Void
    @ObservationIgnored private var held: [UInt16] = []
    @ObservationIgnored private var repeater: Task<Void, Never>?

    init(send: @escaping (Message) -> Void) { self.send = send }

    // MARK: Barra e tastiera su schermo

    func toggle(_ modifier: Modifier) {
        let isOn = latched.insert(modifier).inserted
        if !isOn { latched.remove(modifier) }
        send(.key(KeyPress(usage: modifier.rawValue, isDown: isOn)))
    }

    func tap(_ key: Key) {
        for isDown in [true, false] { send(.key(KeyPress(usage: key.rawValue, isDown: isDown))) }
        releaseLatched()
    }

    func type(_ text: String) {
        send(.text(text))
        releaseLatched()
    }

    // MARK: Tastiera fisica

    func press(_ usage: UInt16) {
        held.append(usage)
        send(.key(KeyPress(usage: usage, isDown: true)))
        repeater?.cancel()
        guard !Self.isModifier(usage) else { return }
        repeater = Task {   // la ripetizione nasce qui: se la rete cade, il Mac non continua a ripetere
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                send(.key(KeyPress(usage: usage, isDown: true)))
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    func release(_ usage: UInt16) {
        guard held.contains(usage) else { return }
        held.removeAll { $0 == usage }
        if !Self.isModifier(usage) { repeater?.cancel(); releaseLatched() }
        send(.key(KeyPress(usage: usage, isDown: false)))
    }

    /// Rilascia tutto: fine sessione o app in secondo piano.
    func reset() {
        held.forEach(release)
        releaseLatched()
        isOnScreen = false
    }

    private func releaseLatched() { latched.forEach(toggle) }

    private static func isModifier(_ usage: UInt16) -> Bool { (0xE0...0xE7).contains(usage) }
}
