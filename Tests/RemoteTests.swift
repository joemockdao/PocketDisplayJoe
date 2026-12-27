import CoreGraphics
import Foundation
import Network
import Testing

@Suite struct PixelSizeTests {
    @Test func keepsProportionsAndNeverUpscales() {
        #expect(PixelSize(width: 1920, height: 1080).fitted(in: PixelSize(width: 2752, height: 2064)) == PixelSize(width: 1920, height: 1080))
        #expect(PixelSize(width: 5120, height: 2880).fitted(in: PixelSize(width: 2560, height: 2064)) == PixelSize(width: 2560, height: 1440))
        #expect(PixelSize(width: 1920, height: 1080).fitted(in: PixelSize(width: 1080, height: 1920)) == PixelSize(width: 1080, height: 608))   // 607,5 → pari
    }
}

@Suite struct RateControllerTests {
    /// Un secondo di video a 60 fps su una rete con questo ritardo di conferma.
    private func second(_ rate: inout RateController, from start: Double, delay: Double) -> (skipped: Int, bitrate: Int?) {
        var skipped = 0
        var pending: [(UInt64, Double)] = []
        for i in 0..<60 {
            let now = start + Double(i) / 60
            while let first = pending.first, first.1 <= now { rate.acknowledged(first.0, at: first.1); pending.removeFirst() }
            if rate.isCongested(at: now) { skipped += 1; continue }
            let id = UInt64(now * 1_000_000)
            rate.sent(id, at: now)
            pending.append((id, now + delay))
        }
        for (id, at) in pending { rate.acknowledged(id, at: at) }
        return (skipped, rate.adapt())
    }

    @Test func steadyNetworkKeepsFullQuality() {
        var rate = RateController(ceiling: 10_000_000)
        for s in 0..<5 {   // 90 ms di percorso: distante, ma senza code
            let result = second(&rate, from: Double(s) * 2, delay: 0.09)
            #expect(result.skipped == 0 && result.bitrate == nil)
        }
    }

    @Test func slowsDownThenRecovers() {
        var rate = RateController(ceiling: 10_000_000)
        _ = second(&rate, from: 0, delay: 0.02)
        let congested = second(&rate, from: 2, delay: 0.4)
        #expect(congested.skipped > 0)
        #expect(congested.bitrate == 7_000_000)
        for s in 2..<10 { _ = second(&rate, from: Double(s) * 2, delay: 0.02) }
        #expect(rate.bitrate == 10_000_000)
    }

    @Test func cautiousStartReachesFullQualityQuickly() {
        var rate = RateController(ceiling: 12_000_000, cautious: true)
        #expect(rate.bitrate == 2_000_000)
        for s in 0..<5 { _ = second(&rate, from: Double(s) * 2, delay: 0.05) }
        #expect(rate.bitrate == 12_000_000)
    }

    @Test func neverBelowFloor() {
        var rate = RateController(ceiling: 1_000_000)
        for i in 0..<20 { rate.sent(UInt64(i), at: 0); _ = rate.isCongested(at: 10); _ = rate.adapt() }
        #expect(rate.bitrate == 600_000)
    }
}

@Suite struct SecurityRulesTests {
    @Test func controlOnlyThroughItsOwnDoor() {
        #expect(Transport.tailscale.allows(.control) && Transport.lan.allows(.control))
        #expect(!Transport.wifi.allows(.control) && !Transport.cable.allows(.control))
    }
    @Test func pairingOnlyOverTheCable() {
        #expect(Transport.cable.allows(.pair))
        for transport in [Transport.wifi, .lan, .tailscale] { #expect(!transport.allows(.pair)) }
    }
    @Test func tailscaleRange() throws {
        for (address, expected) in ["100.64.0.1": true, "100.127.255.254": true, "100.128.0.1": false, "192.168.1.2": false] {
            #expect(Tailscale.contains(try #require(IPv4Address(address))) == expected, "\(address)")
        }
    }
}

@Suite struct KeyboardTests {
    @Test func hidUsagesMapToMacKeys() {
        let expected: [UInt16: CGKeyCode] = [0x04: 0, 0x06: 8, 0x1D: 6, 0x1E: 18, 0x27: 29, 0x28: 36, 0x29: 53, 0x2A: 51, 0x2B: 48, 0x2C: 49,
                                             0x38: 44, 0x3A: 122, 0x45: 111, 0x4F: 124, 0x50: 123, 0x51: 125, 0x52: 126, 0xE0: 59, 0xE3: 55, 0xE7: 54]
        for (usage, code) in expected { #expect(KeyMap.keyCode(for: usage) == code, "\(String(usage, radix: 16))") }
        #expect(KeyMap.keyCode(for: 0xFFFF) == nil)
    }

    @MainActor @Test func layoutFindsShortcutKeys() {
        for character in "acvxz" { #expect(KeyboardLayout.keyCode(for: character) != nil) }
        #expect(KeyboardLayout.keyCode(for: "C") == KeyboardLayout.keyCode(for: "c"))
    }

    @MainActor @Test func latchedModifierReleasesAfterNextKey() {
        var sent: [Message] = []
        let keyboard = RemoteKeyboard { sent.append($0) }
        keyboard.toggle(.command)
        keyboard.type("c")
        #expect(sent == [.key(KeyPress(usage: 0xE3, isDown: true)), .text("c"), .key(KeyPress(usage: 0xE3, isDown: false))])
        #expect(keyboard.latched.isEmpty)
    }

    @MainActor @Test func heldKeyRepeatsUntilReleased() async throws {
        var sent: [Message] = []
        let keyboard = RemoteKeyboard { sent.append($0) }
        keyboard.press(0x2A)
        try await Task.sleep(for: .milliseconds(700))
        keyboard.release(0x2A)
        let count = sent.count
        #expect(count > 4)
        #expect(sent.last == .key(KeyPress(usage: 0x2A, isDown: false)))
        try await Task.sleep(for: .milliseconds(150))
        #expect(sent.count == count)
    }

    @MainActor @Test func resetReleasesEverything() {
        var sent: [Message] = []
        let keyboard = RemoteKeyboard { sent.append($0) }
        keyboard.press(0xE1); keyboard.press(0x04); keyboard.toggle(.option)
        keyboard.reset()
        for usage: UInt16 in [0xE1, 0x04, 0xE2] { #expect(sent.contains(.key(KeyPress(usage: usage, isDown: false)))) }
    }
}

/// Collegamento vero su loopback: TLS con chiave abbinata, scelta dell'indirizzo, errori.
@Suite(.serialized) struct DialerTests {
    private func listener(key: PairingKey) async throws -> (NWListener, UInt16) {
        let listener = try NWListener(using: Link.secure(keys: [key]))
        listener.newConnectionHandler = { connection in
            _ = Task {
                let link = Link(connection)
                try await link.start()
                while true { link.send(try await link.receive()) }   // eco
            }
        }
        listener.start(queue: .main)
        while listener.port == nil || listener.port?.rawValue == 0 { try await Task.sleep(for: .milliseconds(10)) }
        return (listener, listener.port!.rawValue)
    }

    @Test func firstReachableAddressWins() async throws {
        let key = PairingKey.random()
        let (listener, port) = try await listener(key: key)
        defer { listener.cancel() }
        let link = try await Dialer.connect(to: ["inesistente.invalid", "127.0.0.1"], port: port, key: key)
        link.send(.text("ciao"))
        #expect(try await link.receive() == .text("ciao"))
        link.cancel()
    }

    @Test func wrongKeyIsRejected() async throws {
        let (listener, port) = try await listener(key: .random())
        defer { listener.cancel() }
        await #expect(throws: Dialer.Failure.unauthorized) { try await Dialer.connect(to: ["127.0.0.1"], port: port, key: .random()) }
    }

    @Test func unreachableFailsWithinTimeout() async {
        let start = Date()
        await #expect(throws: Dialer.Failure.unreachable) {
            try await Dialer.connect(to: ["192.0.2.1"], key: .random(), timeout: .seconds(1))   // rete di documentazione: non risponde mai
        }
        #expect(Date().timeIntervalSince(start) < 3)
    }
}
