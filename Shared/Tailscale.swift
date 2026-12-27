import Foundation
import Network

/// Riconosce gli indirizzi della rete Tailscale (100.64.0.0/10).
enum Tailscale {
    static func contains(_ address: IPv4Address) -> Bool {
        let bytes = [UInt8](address.rawValue)
        return bytes[0] == 100 && (64...127).contains(bytes[1])
    }

    static func contains(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(let host, _) = endpoint else { return false }
        switch host {
        case .ipv4(let address): return contains(address)
        case .ipv6(let address): return address.asIPv4.map(contains) ?? false   // IPv4 su socket IPv6
        default: return false
        }
    }
}
