import Foundation
import Security

/// Segreto condiviso tra un Mac e un dispositivo per i collegamenti senza cavo (TLS con chiave pre-condivisa).
/// Nasce via cavo USB, un canale già autenticato, e non viaggia mai sulla rete.
struct PairingKey: Codable, Equatable {
    static let idSize = 8, secretSize = 32

    var id: Data        // identificatore pubblico (PSK identity)
    var secret: Data    // 256 bit casuali

    /// TLS tratta l'identificatore come una stringa C: con un byte zero verrebbe troncato e la chiave mai riconosciuta.
    var isUsable: Bool { !id.contains(0) }

    static func random() -> PairingKey {
        PairingKey(id: Data((0..<idSize).map { _ in .random(in: 1 ... .max) }),   // mai zero: vedi `isUsable`
                   secret: Data((0..<secretSize).map { _ in .random(in: .min ... .max) }))
    }
}

/// Un Mac abbinato, come lo conosce il dispositivo. Arriva dal Mac via cavo; `customAddress` lo imposta l'utente.
struct PairedMac: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var key: PairingKey
    var addresses: [String]          // Tailscale e nome `.local`, in ordine di preferenza
    var customAddress: String?

    /// Indirizzi da provare per il controllo remoto: quello scelto dall'utente viene per primo.
    var candidates: [String] { [customAddress].compactMap { $0 } + addresses.filter { $0 != customAddress } }
}

/// Un iPhone o iPad abbinato, come lo conosce il Mac.
struct PairedPhone: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var key: PairingKey
}

/// Archivio nel portachiavi: un elemento per account, valore codificato in JSON.
struct Vault<Value: Codable> {
    let service: String

    /// Il portachiavi non restituisce i dati di più elementi in una sola query: prima gli account, poi ciascun valore.
    func all() -> [Value] {
        let list: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                     kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true]
        var result: CFTypeRef?
        guard SecItemCopyMatching(list as CFDictionary, &result) == errSecSuccess, let items = result as? [[CFString: Any]] else { return [] }
        return items.compactMap { $0[kSecAttrAccount] as? String }.compactMap(load)
    }

    private func load(account: String) -> Value? {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                      kSecAttrAccount: account, kSecReturnData: true]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    func save(_ value: Value, account: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let key: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        if SecItemUpdate(key as CFDictionary, [kSecValueData: data] as CFDictionary) == errSecItemNotFound {
            SecItemAdd(key.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 } as CFDictionary, nil)
        }
    }

    func delete(account: String? = nil) {
        var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
        if let account { query[kSecAttrAccount] = account }
        SecItemDelete(query as CFDictionary)
    }
}

/// Lato dispositivo: i Mac abbinati.
enum PairedMacs {
    static var vault = Vault<PairedMac>(service: "it.joe.pocketdisplay.macs")
    static var all: [PairedMac] { vault.all().sorted { $0.name < $1.name } }

    /// Aggiunge o aggiorna un Mac. Un nuovo abbinamento non cancella l'indirizzo scritto dall'utente.
    static func save(_ mac: PairedMac) {
        var mac = mac
        if mac.customAddress == nil { mac.customAddress = all.first { $0.id == mac.id }?.customAddress }
        vault.save(mac, account: mac.id.uuidString)
    }

    static func setAddress(_ address: String?, for mac: PairedMac) {
        var mac = mac
        mac.customAddress = address
        vault.save(mac, account: mac.id.uuidString)
    }

    static func forget(_ id: UUID) { vault.delete(account: id.uuidString) }
}

/// Lato Mac: i dispositivi abbinati.
enum PairedPhones {
    static var vault = Vault<PairedPhone>(service: "it.joe.pocketdisplay.phones")
    static var all: [PairedPhone] { vault.all() }

    /// Trova (o crea) l'abbinamento di un dispositivo appena collegato via cavo; riesegue sempre il salvataggio
    /// per aggiornare il nome. Se il dispositivo ha dimenticato la chiave, il cavo la ripristina.
    static func ensure(id: UUID, name: String) -> PairingKey {
        let key = all.first { $0.id == id && $0.key.isUsable }?.key ?? .random()
        vault.save(PairedPhone(id: id, name: name, key: key), account: id.uuidString)
        return key
    }

    static func forget(_ id: UUID) { vault.delete(account: id.uuidString) }
}
