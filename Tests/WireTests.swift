import Foundation
import Testing

@Suite struct WireTests {
    private func roundTrip(_ message: Message) -> Message? {
        let frame = message.encoded()
        var header = ByteReader(frame)
        #expect(Int(header.get(UInt32.self) ?? 0) == frame.count - 4)
        return Message(payload: frame.dropFirst(4))
    }

    @Test func hello() {
        let m = Message.hello(Hello(width: 2622, height: 1206, supportsHEVC: true, id: UUID(), name: "iPhone di Giò"))
        #expect(roundTrip(m) == m)
    }
    @Test(arguments: [Purpose.extend, .control, .pair]) func helloPurpose(_ purpose: Purpose) {
        let m = Message.hello(Hello(width: 1, height: 2, supportsHEVC: false, id: UUID(), name: "", purpose: purpose, adaptsDisplay: true))
        #expect(roundTrip(m) == m)
    }
    @Test func pair() {
        let m = Message.pair(PairedMac(id: UUID(), name: "Mac di Giò", key: .random(), addresses: ["100.64.0.1", "mac.local"]))
        #expect(roundTrip(m) == m)
    }
    @Test func input() {
        for m in [Message.key(KeyPress(usage: 0xE3, isDown: true)), .text("perché 👨‍👩‍👧 €"), .ack(.max), .end(.replaced)] { #expect(roundTrip(m) == m) }
    }
    @Test func cursor() {
        let shape = Cursor.Shape(width: 0.01, height: 0.02, hotX: 0.1, hotY: 0.2, png: Data([1, 2, 3]))
        for m in [Message.cursor(Cursor(x: 0.5, y: -0.1)), .cursor(Cursor(x: 1, y: 0, shape: shape))] { #expect(roundTrip(m) == m) }
    }
    @Test func customAddressComesFirst() {
        var mac = PairedMac(id: UUID(), name: "", key: .random(), addresses: ["a", "b"])
        #expect(mac.candidates == ["a", "b"])
        mac.customAddress = "b"
        #expect(mac.candidates == ["b", "a"])
    }
    @Test func pairingKeysAreRandomAndSized() {
        let a = PairingKey.random(), b = PairingKey.random()
        #expect(a != b)
        #expect((0..<2000).allSatisfy { _ in PairingKey.random().isUsable })
        #expect(a.id.count == PairingKey.idSize && a.secret.count == PairingKey.secretSize)
    }
    @Test func vaultRoundTrip() {
        let vault = Vault<PairedPhone>(service: "it.joe.pocketdisplay.tests.\(UUID())")
        defer { vault.delete() }
        let phone = PairedPhone(id: UUID(), name: "Test", key: .random())
        vault.save(phone, account: "a")
        vault.save(PairedPhone(id: phone.id, name: "Rinominato", key: phone.key), account: "a")   // aggiorna, non duplica
        #expect(vault.all().map(\.name) == ["Rinominato"])
        vault.delete(account: "a")
        #expect(vault.all().isEmpty)
    }
    @Test func config() { let m = Message.config(StreamConfig(codec: .hevc, width: 2556, height: 1206, fps: 60)); #expect(roundTrip(m) == m) }
    @Test func parameterSets() { let m = Message.parameterSets([Data([1, 2, 3]), Data(repeating: 9, count: 300)]); #expect(roundTrip(m) == m) }
    @Test func frame() { let m = Message.frame(Data((0..<255).map { UInt8($0) }), keyframe: true, time: 1_234_567_890_123); #expect(roundTrip(m) == m) }
    @Test func touch() { let m = Message.touch(Touch(phase: .scroll, x: 0.25, y: 0.75, dx: -3.5, dy: 12)); #expect(roundTrip(m) == m) }
    @Test func keyframeRequest() { #expect(roundTrip(.keyframeRequest) == .keyframeRequest) }
    @Test func malformed() {
        #expect(Message(payload: Data()) == nil)
        #expect(Message(payload: Data([99])) == nil)
        #expect(Message(payload: Data([5, 0])) == nil)   // touch troncato
    }
}
