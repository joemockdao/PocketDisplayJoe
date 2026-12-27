import XCTest

/// Prova con l'app Mac vera, avviata a parte con `-tcpHost 127.0.0.1 -remoteEnabled YES`.
/// Si attiva con la variabile `TEST_RUNNER_REAL_MAC=1`; non tocca lo schermo, quindi non clicca nulla sul Mac.
@MainActor
final class RealMacUITests: XCTestCase {
    func testShowsTheRealScreen() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["REAL_MAC"] == "1", "richiede l'app Mac in esecuzione")
        let app = XCUIApplication()
        app.launchArguments = ["-mode", "control"]
        app.launch()
        let row = app.buttons["mac-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "abbinamento")
        row.tap()
        XCTAssertTrue(app.buttons["bar-disconnect"].waitForExistence(timeout: 15), "sessione")
        try await Task.sleep(for: .seconds(12))   // il tempo di confrontare le due immagini dall'esterno
        XCTAssertTrue(app.buttons["bar-disconnect"].exists, "la sessione regge")
        app.buttons["bar-disconnect"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }
}
