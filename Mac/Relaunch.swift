import AppKit

/// Registrazione schermo vale solo dal riavvio dell'app: chiude questa copia e ne apre una nuova.
enum Relaunch {
    static func now() {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Aspetta l'uscita della vecchia copia, così la nuova trova libera la porta del controllo remoto.
        shell.arguments = ["-c", "while kill -0 $1 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", Bundle.main.bundlePath, "\(ProcessInfo.processInfo.processIdentifier)"]
        guard (try? shell.run()) != nil else { return }
        NSApplication.shared.terminate(nil)
    }
}
