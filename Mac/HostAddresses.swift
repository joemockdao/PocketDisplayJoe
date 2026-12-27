import Foundation
import Network
import SystemConfiguration

/// Indirizzi con cui un dispositivo può raggiungere questo Mac.
enum HostAddresses {
    /// Prima Tailscale (vale ovunque), poi il nome sulla rete locale.
    static var all: [String] { [tailscale, local].compactMap { $0 } }

    static var local: String? { (SCDynamicStoreCopyLocalHostName(nil) as String?).map { "\($0).local" } }

    static var tailscale: String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        return sequence(first: list, next: { $0?.pointee.ifa_next }).lazy
            .compactMap { $0?.pointee }
            .filter { $0.ifa_addr?.pointee.sa_family == UInt8(AF_INET) && String(cString: $0.ifa_name).hasPrefix("utun") }
            .compactMap { interface in
                interface.ifa_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { socket in
                    withUnsafeBytes(of: socket.pointee.sin_addr) { IPv4Address(Data($0)) }
                }
            }
            .first(where: Tailscale.contains)
            .map { "\($0)" }
    }
}
