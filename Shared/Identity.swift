import Foundation

/// Identità stabile di questo dispositivo (iPhone, iPad o Mac): serve a riconoscerlo tra un collegamento e l'altro.
enum Identity {
    static let deviceID: UUID = {
        let key = "phoneID"   // nome storico: cambiarlo farebbe perdere gli abbinamenti esistenti
        if let saved = UserDefaults.standard.string(forKey: key), let id = UUID(uuidString: saved) { return id }
        let id = UUID()
        UserDefaults.standard.set(id.uuidString, forKey: key)
        return id
    }()
}
