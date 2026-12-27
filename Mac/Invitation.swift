import Foundation

extension PairedPhones {
    /// Ciò che il dispositivo deve sapere di questo Mac per ritrovarlo senza cavo.
    static func invitation(for hello: Hello) -> PairedMac {
        PairedMac(id: Identity.deviceID, name: Host.current().localizedName ?? ProcessInfo.processInfo.hostName,
                  key: ensure(id: hello.id, name: hello.name), addresses: HostAddresses.all)
    }
}
