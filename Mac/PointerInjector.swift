import CoreGraphics
import Foundation

/// Trasforma i tocchi in eventi mouse/scroll sul display trasmesso (richiede Accessibilità).
final class PointerInjector {
    private let bounds: () -> CGRect
    private var clickCount: Int64 = 0
    private var lastDown = (time: Date.distantPast, point: CGPoint.zero)
    private var pressedAt: CGPoint?   // pulsante sinistro premuto, ultima posizione

    init(bounds: @escaping () -> CGRect) { self.bounds = bounds }

    func handle(_ touch: Touch, flags: CGEventFlags) {
        guard touch.x.isFinite, touch.y.isFinite, touch.dx.isFinite, touch.dy.isFinite else { return }
        let b = bounds()
        let point = CGPoint(x: min(b.minX + CGFloat(touch.x) * b.width, b.maxX - 1), y: min(b.minY + CGFloat(touch.y) * b.height, b.maxY - 1))
        switch touch.phase {
        case .hover: post(.mouseMoved, at: point, flags)
        case .began:
            post(.mouseMoved, at: point, flags)
            let isRepeat = Date().timeIntervalSince(lastDown.time) < 0.35 && hypot(point.x - lastDown.point.x, point.y - lastDown.point.y) < 12
            clickCount = isRepeat ? clickCount + 1 : 1
            lastDown = (Date(), point)
            pressedAt = point
            post(.leftMouseDown, at: point, flags)
        case .moved:
            guard pressedAt != nil else { return }
            pressedAt = point
            post(.leftMouseDragged, at: point, flags)
        case .ended:
            pressedAt = nil
            post(.leftMouseUp, at: point, flags)
        case .secondaryClick:
            clickCount = 1
            post(.mouseMoved, at: point, flags)
            post(.rightMouseDown, at: point, flags, button: .right)
            post(.rightMouseUp, at: point, flags, button: .right)
        case .scroll:
            post(.mouseMoved, at: point, flags)
            let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                wheel1: Int32(clamping: Int(touch.dy)), wheel2: Int32(clamping: Int(touch.dx)), wheel3: 0)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Se il collegamento cade durante un trascinamento il pulsante non deve restare premuto.
    func releaseAll() {
        guard let point = pressedAt else { return }
        pressedAt = nil
        post(.leftMouseUp, at: point, [])
    }

    private func post(_ type: CGEventType, at point: CGPoint, _ flags: CGEventFlags, button: CGMouseButton = .left) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        event?.setIntegerValueField(.mouseEventClickState, value: clickCount)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
    }
}
