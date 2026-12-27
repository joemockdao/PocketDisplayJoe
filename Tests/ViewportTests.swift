import CoreGraphics
import Testing

@Suite struct ViewportTests {
    /// iPhone in orizzontale che guarda un Mac 16:9.
    private var phone: Viewport {
        var v = Viewport()
        v.bounds = CGSize(width: 900, height: 360)
        v.video = CGSize(width: 1920, height: 1080)
        return v
    }

    private func isClose(_ a: CGPoint, _ b: CGPoint, _ tolerance: CGFloat = 0.001) -> Bool { abs(a.x - b.x) < tolerance && abs(a.y - b.y) < tolerance }

    @Test func fitsAndCenters() { #expect(phone.frame == CGRect(x: 130, y: 0, width: 640, height: 360)) }

    @Test func positionsRoundTrip() {
        var v = phone
        v.zoom(by: 2.5, around: CGPoint(x: 300, y: 100))
        let point = CGPoint(x: 0.4, y: 0.3)
        #expect(isClose(v.normalized(v.position(of: point)), point))
    }

    @Test func zoomKeepsThePointUnderTheFingers() {
        var v = phone
        let anchor = CGPoint(x: 450, y: 200), before = v.normalized(anchor)
        v.zoom(by: 3, around: anchor)
        #expect(isClose(v.normalized(anchor), before))
    }

    @Test func zoomIsLimitedAndNeverShowsEmptySpace() {
        var v = phone
        v.zoom(by: 100, around: .zero)
        #expect(v.zoom == Viewport.zoomRange.upperBound)
        v.pan(by: CGPoint(x: 99_999, y: 99_999))
        #expect(abs(v.frame.minX) < 0.01 && abs(v.frame.minY) < 0.01)
        v.zoom(by: 0.0001, around: .zero)
        #expect(v.zoom == 1 && v.frame == phone.frame)
    }

    @Test func followsThePointer() {
        var v = phone
        v.zoom(by: 4, around: .zero)
        for corner in [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0.9, y: 0.1)] {
            v.reveal(corner)
            #expect(CGRect(origin: .zero, size: v.bounds).insetBy(dx: -0.01, dy: -0.01).contains(v.position(of: corner)))
        }
    }

    @Test func keyboardFillsTheWidth() {
        var v = phone
        v.bounds.height = 110
        v.fillsWidth = true
        v.reveal(CGPoint(x: 0.5, y: 1))
        #expect(abs(v.frame.width - 900) < 0.01 && abs(v.frame.maxY - 110) < 0.01)
    }

    @Test func slowIsPreciseFastIsFar() {
        #expect(PointerSpeed.gain(velocity: 20) < 1)
        #expect(PointerSpeed.gain(velocity: 2000) > 2.5)
        #expect(PointerSpeed.gain(velocity: 300) > PointerSpeed.gain(velocity: 100))
    }
}
