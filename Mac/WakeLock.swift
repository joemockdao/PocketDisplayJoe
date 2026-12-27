import Foundation
import IOKit.pwr_mgt

/// Accende lo schermo e lo tiene acceso finché l'oggetto è vivo: uno schermo spento non si può trasmettere.
final class WakeLock {
    private let activity: NSObjectProtocol

    init(reason: String) {
        var assertion = IOPMAssertionID(0)
        IOPMAssertionDeclareUserActivity(reason as CFString, kIOPMUserActiveLocal, &assertion)
        activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: reason)
    }

    deinit { ProcessInfo.processInfo.endActivity(activity) }
}
