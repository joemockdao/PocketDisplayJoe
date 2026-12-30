import Foundation

/// Il cavo verso i dispositivi Android: come `Usbmux`, ma parla con il server adb di questo Mac
/// (serve il debug USB attivo sul dispositivo e adb avviato, per esempio da Android Studio).
enum Adb {
    enum Failure: Error { case refused, badReply }

    /// Seriali dei dispositivi pronti, a ogni cambiamento. Finché il server adb non c'è, si riprova con calma.
    static func devices() -> AsyncStream<Set<String>> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    if let link = try? await open("host:track-devices") {
                        while let list = try? await text(link) {
                            continuation.yield(ready(in: list))
                        }
                        link.cancel()
                        continuation.yield([])
                    }
                    try? await Task.sleep(for: .seconds(5))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Una riga per dispositivo: `<seriale>\t<stato>`; `device` = autorizzato e pronto.
    private static func ready(in list: String) -> Set<String> {
        let rows = list.split(separator: "\n").map { $0.split(separator: "\t") }
        return Set(rows.filter { $0.last == "device" }.map { String($0[0]) })
    }

    /// Tunnel verso `port` dell'app sul dispositivo; dopo le due risposte il socket è un pipe di byte.
    static func connect(to serial: String, port: UInt16) async throws -> Link {
        let link = try await open("host:transport:\(serial)")
        do { try await request("tcp:\(port)", on: link) } catch { link.cancel(); throw error }
        return link
    }

    private static func open(_ service: String) async throws -> Link {
        let link = Link(host: "127.0.0.1", port: 5037)
        try await link.start()
        do { try await request(service, on: link) } catch { link.cancel(); throw error }
        return link
    }

    /// Richiesta adb: lunghezza in 4 cifre esadecimali + testo; risposta `OKAY` o `FAIL`.
    private static func request(_ service: String, on link: Link) async throws {
        link.sendRaw(Data(String(format: "%04x", service.utf8.count).utf8) + Data(service.utf8))
        guard try await link.readExactly(4) == Data("OKAY".utf8) else { throw Failure.refused }
    }

    private static func text(_ link: Link) async throws -> String {
        guard let length = Int(String(decoding: try await link.readExactly(4), as: UTF8.self), radix: 16) else { throw Failure.badReply }
        return String(decoding: try await link.readExactly(length), as: UTF8.self)
    }
}
