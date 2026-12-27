import Foundation

/// Protocollo Mac ⇄ dispositivo (iPhone o iPad). Frame: `[u32 lunghezza][u8 tipo][corpo]`, tutto big-endian.
enum Wire {
    /// Porta TCP su cui il dispositivo ascolta come secondo schermo (raggiunta via usbmuxd).
    static let port: UInt16 = 9000
    /// Porta TCP su cui il Mac ascolta per il controllo remoto (solo TLS con chiave abbinata).
    static let remotePort: UInt16 = 9001
    static let maxPayload = 16 << 20
}

enum Codec: UInt8 {
    case h264, hevc
    var label: String { self == .hevc ? "HEVC" : "H.264" }
}

/// Che cosa chiede il dispositivo al Mac.
enum Purpose: UInt8 {
    case extend    // diventare un secondo schermo
    case control   // vedere e usare lo schermo principale
    case pair      // solo ricevere la chiave (via cavo)
}

/// Dispositivo → Mac: dimensioni dell'area visibile in pixel, capacità, identità e richiesta.
struct Hello: Equatable {
    var width: Int
    var height: Int
    var supportsHEVC: Bool
    var id: UUID
    var name: String
    var purpose = Purpose.extend
    /// Controllo remoto: il Mac adotta le misure di questo schermo invece di mostrare il proprio.
    var adaptsDisplay = false
}

/// Mac → dispositivo: formato dello stream che sta per partire.
struct StreamConfig: Equatable {
    var codec: Codec
    var width: Int
    var height: Int
    var fps: Int
}

/// Dispositivo → Mac: input puntatore. x/y normalizzati 0…1 (origine in alto a sinistra);
/// dx/dy in punti, usati solo da `.scroll`.
struct Touch: Equatable {
    enum Phase: UInt8 { case began, moved, ended, scroll, hover, secondaryClick }
    var phase: Phase
    var x: Float
    var y: Float
    var dx: Float = 0
    var dy: Float = 0
}

/// Dispositivo → Mac: un tasto fisico, identificato dal codice USB HID (indipendente dal layout).
struct KeyPress: Equatable {
    var usage: UInt16
    var isDown: Bool
}

/// Mac → dispositivo: il puntatore del Mac, disegnato dal dispositivo sopra il video. Misure in frazioni dello schermo.
struct Cursor: Equatable {
    struct Shape: Equatable {
        var width: Float
        var height: Float
        var hotX: Float     // punto attivo, in frazioni dell'immagine
        var hotY: Float
        var png: Data
    }
    var x: Float
    var y: Float
    var shape: Shape?       // presente solo quando cambia
}

/// Mac → dispositivo: perché il Mac chiude una sessione di controllo. Dopo questo messaggio non ci si ricollega da soli.
enum EndReason: UInt8, CaseIterable { case stopped, replaced, permissions, failed }

enum Message: Equatable {
    case hello(Hello)
    case config(StreamConfig)
    case parameterSets([Data])
    case frame(Data, keyframe: Bool, time: UInt64)   // campioni AVCC (lunghezza a 4 byte); `time` = istante di cattura in µs
    case touch(Touch)
    case keyframeRequest
    case pair(PairedMac)       // Mac → dispositivo, solo via cavo: chiave e indirizzi per i collegamenti senza cavo
    case key(KeyPress)
    case text(String)          // testo già composto (tastiera su schermo, dettatura, emoji)
    case ack(UInt64)           // dispositivo → Mac: ricevuto il frame con questo `time`
    case end(EndReason)
    case cursor(Cursor)
}

extension Message {
    private enum Kind: UInt8 { case hello = 1, config, parameterSets, frame, touch, keyframeRequest, pair, key, text, ack, end, cursor }

    /// Frame completo pronto per il socket.
    func encoded() -> Data {
        var body = ByteWriter()
        let kind: Kind
        switch self {
        case .hello(let h):
            kind = .hello
            body.put(UInt16(h.width)); body.put(UInt16(h.height)); body.put(UInt8(h.supportsHEVC ? 1 : 0))
            let name = Data(h.name.utf8.prefix(60))
            body.put(h.id.data); body.put(UInt8(name.count)); body.put(name)
            body.put(h.purpose.rawValue); body.put(UInt8(h.adaptsDisplay ? 1 : 0))
        case .config(let c):
            kind = .config
            body.put(c.codec.rawValue); body.put(UInt16(c.width)); body.put(UInt16(c.height)); body.put(UInt8(c.fps))
        case .parameterSets(let sets):
            kind = .parameterSets
            body.put(UInt8(sets.count))
            for set in sets { body.put(UInt16(set.count)); body.put(set) }
        case .frame(let data, let keyframe, let time):
            kind = .frame
            body.put(UInt8(keyframe ? 1 : 0)); body.put(time); body.put(data)
        case .touch(let t):
            kind = .touch
            body.put(t.phase.rawValue); body.put(t.x); body.put(t.y); body.put(t.dx); body.put(t.dy)
        case .keyframeRequest:
            kind = .keyframeRequest
        case .pair(let mac):
            kind = .pair
            body.put(mac.key.id); body.put(mac.key.secret); body.put(mac.id.data); body.put(mac.name)
            body.put(UInt8(mac.addresses.count))
            for address in mac.addresses { body.put(address) }
        case .key(let k):
            kind = .key
            body.put(k.usage); body.put(UInt8(k.isDown ? 1 : 0))
        case .text(let text):
            kind = .text
            body.put(text)
        case .ack(let time):
            kind = .ack
            body.put(time)
        case .end(let reason):
            kind = .end
            body.put(reason.rawValue)
        case .cursor(let c):
            kind = .cursor
            body.put(c.x); body.put(c.y)
            if let s = c.shape { body.put(s.width); body.put(s.height); body.put(s.hotX); body.put(s.hotY); body.put(s.png) }
        }
        var out = ByteWriter()
        out.put(UInt32(body.data.count + 1)); out.put(kind.rawValue); out.put(body.data)
        return out.data
    }

    /// Decodifica un payload (tipo + corpo, senza la lunghezza). nil se malformato.
    init?(payload: Data) {
        var r = ByteReader(payload)
        guard let raw = r.get(UInt8.self), let kind = Kind(rawValue: raw) else { return nil }
        switch kind {
        case .hello:
            guard let w = r.get(UInt16.self), let h = r.get(UInt16.self), let hevc = r.get(UInt8.self),
                  let id = r.bytes(16), let n = r.get(UInt8.self), let name = r.bytes(Int(n)),
                  let purpose = r.get(UInt8.self).flatMap(Purpose.init(rawValue:)) else { return nil }
            self = .hello(Hello(width: Int(w), height: Int(h), supportsHEVC: hevc != 0,
                                id: UUID(data: id), name: String(decoding: name, as: UTF8.self), purpose: purpose,
                                adaptsDisplay: r.get(UInt8.self) == 1))   // assente nelle versioni precedenti
        case .config:
            guard let c = r.get(UInt8.self).flatMap(Codec.init(rawValue:)),
                  let w = r.get(UInt16.self), let h = r.get(UInt16.self), let fps = r.get(UInt8.self) else { return nil }
            self = .config(StreamConfig(codec: c, width: Int(w), height: Int(h), fps: Int(fps)))
        case .parameterSets:
            guard let count = r.get(UInt8.self) else { return nil }
            var sets: [Data] = []
            for _ in 0..<count {
                guard let n = r.get(UInt16.self), let set = r.bytes(Int(n)) else { return nil }
                sets.append(set)
            }
            self = .parameterSets(sets)
        case .frame:
            guard let key = r.get(UInt8.self), let time = r.get(UInt64.self) else { return nil }
            self = .frame(r.rest(), keyframe: key != 0, time: time)
        case .touch:
            guard let p = r.get(UInt8.self).flatMap(Touch.Phase.init(rawValue:)),
                  let x = r.float(), let y = r.float(), let dx = r.float(), let dy = r.float() else { return nil }
            self = .touch(Touch(phase: p, x: x, y: y, dx: dx, dy: dy))
        case .keyframeRequest:
            self = .keyframeRequest
        case .pair:
            guard let id = r.bytes(PairingKey.idSize), let secret = r.bytes(PairingKey.secretSize),
                  let mac = r.bytes(16), let name = r.text(), let count = r.get(UInt8.self) else { return nil }
            var addresses: [String] = []
            for _ in 0..<count {
                guard let address = r.text() else { return nil }
                addresses.append(address)
            }
            self = .pair(PairedMac(id: UUID(data: mac), name: name, key: PairingKey(id: id, secret: secret), addresses: addresses))
        case .key:
            guard let usage = r.get(UInt16.self), let down = r.get(UInt8.self) else { return nil }
            self = .key(KeyPress(usage: usage, isDown: down != 0))
        case .text:
            guard let text = r.text() else { return nil }
            self = .text(text)
        case .ack:
            guard let time = r.get(UInt64.self) else { return nil }
            self = .ack(time)
        case .end:
            guard let reason = r.get(UInt8.self).flatMap(EndReason.init(rawValue:)) else { return nil }
            self = .end(reason)
        case .cursor:
            guard let x = r.float(), let y = r.float() else { return nil }
            var cursor = Cursor(x: x, y: y)
            if r.remaining > 0 {
                guard let w = r.float(), let h = r.float(), let hotX = r.float(), let hotY = r.float() else { return nil }
                cursor.shape = Cursor.Shape(width: w, height: h, hotX: hotX, hotY: hotY, png: r.rest())
            }
            self = .cursor(cursor)
        }
    }
}

extension UUID {
    var data: Data { withUnsafeBytes(of: uuid) { Data($0) } }
    init(data: Data) { self.init(uuid: data.withUnsafeBytes { $0.loadUnaligned(as: uuid_t.self) }) }
}
