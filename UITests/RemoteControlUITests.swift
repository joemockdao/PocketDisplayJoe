import XCTest

/// Il controllo remoto visto da chi usa il dispositivo: abbinamento, gesti, tasti, errori.
@MainActor
final class RemoteControlUITests: XCTestCase {
    private var app: XCUIApplication!
    private var mac: FakeMac!

    override func setUp() async throws {
        continueAfterFailure = true   // con i test async un arresto immediato blocca il runner
        executionTimeAllowance = 120
        mac = FakeMac()
        app = XCUIApplication()
        app.launchArguments = name.contains("Trackpad") ? ["-pointerMode", "trackpad"] : ["-pointerMode", "direct"]
        app.launchArguments += ["-adaptsDisplay", "NO"]
        app.launchArguments += ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                               "-mode", "control"]   // in "Secondo schermo" il pallino pulsa sempre e XCTest attenderebbe la quiete
        app.launch()
        while row.waitForExistence(timeout: 1) { forget() }
    }

    override func tearDown() async throws {
        mac.stop()
        if app.buttons["bar-disconnect"].exists { app.buttons["bar-disconnect"].tap() }
        if row.waitForExistence(timeout: 2) { forget() }
    }

    private var row: XCUIElement { app.buttons["mac-row"].firstMatch }
    private var macScreen: XCUIElement { app.descendants(matching: .any)["mac-screen"].firstMatch }
    private var screen: XCUICoordinate { macScreen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) }

    private func forget() {
        app.buttons["Altre opzioni"].firstMatch.tap()
        app.buttons["Dimentica questo Mac"].tap()
        _ = row.waitForNonExistence(timeout: 2)
    }

    private func pair() async throws {
        let hello = try await mac.pair()
        XCTAssertEqual(hello.purpose, .pair)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    private func connect() async throws {
        try await pair()
        try mac.listen()
        row.tap()
        XCTAssertTrue(app.buttons["bar-toggle"].waitForExistence(timeout: 10))
        if !app.buttons["bar-disconnect"].exists { app.buttons["bar-toggle"].tap() }   // su iPad parte ridotta
        XCTAssertTrue(app.buttons["bar-disconnect"].waitForExistence(timeout: 3))
        guard case .hello(let hello)? = mac.messages.first else { return XCTFail("hello mancante") }
        XCTAssertEqual(hello.purpose, .control)
        try await Task.sleep(for: .seconds(1))
        mac.clear()
    }

    private func expect(_ what: String, _ condition: ([Message]) -> Bool) async throws {
        for _ in 0..<50 { if condition(mac.messages) { return }; try await Task.sleep(for: .milliseconds(100)) }
        capture("errore")
        XCTFail("\(what): \(mac.messages.suffix(20))")
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func touches(_ messages: [Message]) -> [Touch] { messages.compactMap { if case .touch(let t) = $0 { t } else { nil } } }

    func testHomeAndAddress() async throws {
        capture("controllo-vuoto")
        try await pair()
        capture("mac-abbinato")

        app.buttons["Altre opzioni"].tap()
        app.buttons["Modifica indirizzo"].tap()
        let field = app.textFields["address-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("mio-mac.tailnet.ts.net")
        capture("indirizzo")
        app.buttons["Salva"].tap()
        XCTAssertTrue(app.staticTexts["mio-mac.tailnet.ts.net"].waitForExistence(timeout: 3) || row.label.contains("mio-mac.tailnet.ts.net"))
    }

    func testPointerGestures() async throws {
        try await connect()
        capture("sessione")
        screen.tap()
        try await expect("clic al centro") { m in
            let t = self.touches(m)
            return t.map(\.phase) == [.began, .ended] && abs(t[0].x - 0.5) < 0.02 && abs(t[0].y - 0.5) < 0.02
        }
        mac.clear()
        screen.press(forDuration: 0.2, thenDragTo: screen.withOffset(CGVector(dx: 120, dy: 40)))
        try await expect("trascinamento") { m in
            let t = self.touches(m)
            return t.first?.phase == .began && t.last?.phase == .ended && t.contains { $0.phase == .moved } && t.last!.x > t.first!.x
        }
        mac.clear()
        macScreen.twoFingerTap()
        try await expect("clic destro, senza clic sinistro") { m in self.touches(m).map(\.phase) == [.secondaryClick] }
    }

    func testTrackpadGestures() async throws {
        try await connect()
        capture("trackpad")
        let corner = macScreen.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        corner.tap()
        try await expect("il tocco clicca dov'è il puntatore, non sotto il dito") { m in
            let t = self.touches(m)
            return t.map(\.phase) == [.began, .ended] && t.allSatisfy { abs($0.x - 0.5) < 0.01 && abs($0.y - 0.5) < 0.01 }
        }
        mac.clear()
        corner.press(forDuration: 0.05, thenDragTo: corner.withOffset(CGVector(dx: 100, dy: 0)))
        try await expect("il dito sposta il puntatore senza cliccare") { m in
            let t = self.touches(m)
            return t.count > 3 && t.allSatisfy { $0.phase == .hover } && t.last!.x > 0.55 && abs(t.last!.y - 0.5) < 0.03
        }
        mac.clear()
        corner.press(forDuration: 0.8, thenDragTo: corner.withOffset(CGVector(dx: 80, dy: 0)))
        try await expect("tenere premuto trascina") { m in
            let p = self.touches(m).map(\.phase)
            return p.first == .began && p.last == .ended && p.contains(.moved) && !p.contains(.hover)
        }
        mac.clear()
        macScreen.twoFingerTap()
        try await expect("clic destro") { m in self.touches(m).map(\.phase) == [.secondaryClick] }

        macScreen.pinch(withScale: 3, velocity: 3)
        XCTAssertTrue(app.buttons["bar-zoom"].waitForExistence(timeout: 3), "zoom")
        capture("zoom")
        mac.clear()
        corner.tap()
        try await expect("con lo zoom il clic resta sul puntatore") { m in self.touches(m).map(\.phase) == [.began, .ended] }
        app.buttons["bar-zoom"].tap()
        XCTAssertTrue(app.buttons["bar-zoom"].waitForNonExistence(timeout: 3))

        app.buttons["bar-options"].tap()
        capture("opzioni")
        app.buttons["Tocco diretto"].tap()
        mac.clear()
        corner.tap()
        try await expect("tocco diretto dopo il cambio") { m in self.touches(m).first.map { $0.x < 0.3 } ?? false }
    }

    /// Barra ridotta = video su tutto lo schermo; "Riempi questo dispositivo" ricollega chiedendo uno schermo su misura.
    func testFullScreenAndAdaptedDisplay() async throws {
        try await pair()
        try mac.listen()
        row.tap()
        let toggle = app.buttons["bar-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        if app.buttons["bar-disconnect"].exists { toggle.tap() }
        XCTAssertTrue(app.buttons["bar-disconnect"].waitForNonExistence(timeout: 3))
        try await Task.sleep(for: .seconds(6))   // il suggerimento dei gesti scompare
        capture("schermo-intero")
        XCTAssertEqual(macScreen.frame.height, app.frame.height, accuracy: 1)

        toggle.tap()
        XCTAssertTrue(app.buttons["bar-disconnect"].waitForExistence(timeout: 3))
        XCTAssertLessThan(macScreen.frame.height, app.frame.height)
        mac.clear()
        app.buttons["bar-options"].tap()
        app.buttons["Riempi questo dispositivo"].tap()
        try await expect("schermo su misura") { $0.contains { if case .hello(let h) = $0 { h.adaptsDisplay && h.height > 0 } else { false } } }
        try await Task.sleep(for: .seconds(2))
        capture("su-misura")
        XCTAssertEqual(mac.messages.filter { if case .hello = $0 { true } else { false } }.count, 1, "un solo ricollegamento")
    }

    func testKeys() async throws {
        try await connect()
        app.buttons["bar-escape"].tap()
        try await expect("esc") { $0 == [.key(KeyPress(usage: 0x29, isDown: true)), .key(KeyPress(usage: 0x29, isDown: false))] }
        mac.clear()

        app.buttons["bar-keyboard"].tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "tastiera su schermo")
        XCTAssertTrue(app.buttons["bar-command"].isHittable, "la barra resta sopra la tastiera")
        capture("tastiera")
        app.buttons["bar-command"].tap()
        keyboard.keys["c"].tap()
        try await expect("⌘C") {
            $0 == [.key(KeyPress(usage: 0xE3, isDown: true)), .text("c"), .key(KeyPress(usage: 0xE3, isDown: false))]
        }
        XCTAssertFalse(app.buttons["bar-command"].isSelected)
        mac.clear()
        keyboard.keys["a"].tap()
        try await expect("testo") { $0 == [.text("a")] }
        app.buttons["bar-keyboard"].tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))

        app.buttons["bar-toggle"].tap()
        XCTAssertTrue(app.buttons["bar-escape"].waitForNonExistence(timeout: 3))
        capture("barra-ridotta")
        app.buttons["bar-toggle"].tap()
        XCTAssertTrue(app.buttons["bar-escape"].waitForExistence(timeout: 3))
    }

    func testReconnectsThenRespectsTheMac() async throws {
        try await connect()
        mac.drop()
        try await expect("ricollegamento automatico") { $0.contains { if case .hello = $0 { true } else { false } } }
        XCTAssertTrue(app.buttons["bar-disconnect"].waitForExistence(timeout: 5))
        mac.clear()
        mac.end(.stopped)
        XCTAssertTrue(app.staticTexts["Sessione chiusa dal Mac."].waitForExistence(timeout: 5))
        capture("chiusa-dal-mac")
        try await Task.sleep(for: .seconds(3))
        XCTAssertTrue(mac.messages.isEmpty, "non deve ricollegarsi da solo")
    }

    func testErrors() async throws {
        try await pair()
        row.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Mac non raggiungibile'")).firstMatch.waitForExistence(timeout: 12))
        capture("non-raggiungibile")
        try mac.listen(keys: [.random()])
        row.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Questo Mac non riconosce'")).firstMatch.waitForExistence(timeout: 12))
    }

    func testDisconnect() async throws {
        try await connect()
        app.buttons["bar-disconnect"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bar-disconnect"].exists)
    }
}
