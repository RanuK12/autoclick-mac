import AppKit
import CoreGraphics

class OverlayWindow: NSWindow {}

enum CoordinateConverter {
    static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func appKitToCG(_ point: NSPoint) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    static func cgToAppKit(_ point: CGPoint) -> NSPoint {
        NSPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    static func currentCursorCG() -> CGPoint {
        if let loc = CGEvent(source: nil)?.location {
            return loc
        }
        return appKitToCG(NSEvent.mouseLocation)
    }
}

// MARK: - Fullscreen Interactive Coordinate Picker

@MainActor
final class ScreenPickerController {
    private var windows: [PickerOverlayWindow] = []
    private var onPick: ((CGPoint) -> Void)?
    private var onCancel: (() -> Void)?
    private var keyMonitor: Any?

    func beginPicking(onPick: @escaping (CGPoint) -> Void, onCancel: @escaping () -> Void) {
        cleanup()
        self.onPick = onPick
        self.onCancel = onCancel

        for screen in NSScreen.screens {
            let win = PickerOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            win.setFrame(screen.frame, display: true)
            win.level = .screenSaver
            win.isOpaque = false
            win.backgroundColor = NSColor.black.withAlphaComponent(0.18)
            win.ignoresMouseEvents = false
            win.acceptsMouseMovedEvents = true
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let pickerView = PickerOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
            pickerView.isPrimary = (screen == NSScreen.screens.first)
            pickerView.onClick = { [weak self] in
                let cgPoint = CoordinateConverter.currentCursorCG()
                self?.finishWithPick(cgPoint)
            }
            pickerView.onEscape = { [weak self] in
                self?.finishWithCancel()
            }
            win.contentView = pickerView
            win.makeKeyAndOrderFront(nil)
            windows.append(win)
        }

        NSApplication.shared.activate(ignoringOtherApps: true)
        windows.first?.makeKey()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // ESC
                self?.finishWithCancel()
                return nil
            }
            return event
        }
    }

    private func finishWithPick(_ point: CGPoint) {
        let callback = onPick
        cleanup()
        callback?(point)
    }

    private func finishWithCancel() {
        let callback = onCancel
        cleanup()
        callback?()
    }

    func cleanup() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        for win in windows {
            win.orderOut(nil)
        }
        windows.removeAll()
        NSCursor.arrow.set()
        onPick = nil
        onCancel = nil
    }
}

private final class PickerOverlayWindow: OverlayWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class PickerOverlayView: NSView {
    var isPrimary: Bool = false
    var onClick: (() -> Void)?
    var onEscape: (() -> Void)?

    private var mouseLocal: NSPoint = .zero
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .cursorUpdate, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseMoved(with event: NSEvent) {
        mouseLocal = convert(event.locationInWindow, from: nil)
        NSCursor.crosshair.set()
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        // Subtle crosshair guide lines on cursor
        if bounds.contains(mouseLocal) && mouseLocal != .zero {
            NSColor.white.withAlphaComponent(0.45).setStroke()
            let hPath = NSBezierPath()
            hPath.move(to: NSPoint(x: 0, y: mouseLocal.y))
            hPath.line(to: NSPoint(x: bounds.width, y: mouseLocal.y))
            hPath.lineWidth = 1
            hPath.stroke()

            let vPath = NSBezierPath()
            vPath.move(to: NSPoint(x: mouseLocal.x, y: 0))
            vPath.line(to: NSPoint(x: mouseLocal.x, y: bounds.height))
            vPath.lineWidth = 1
            vPath.stroke()

            // Target circle around cursor
            let ringRect = NSRect(x: mouseLocal.x - 14, y: mouseLocal.y - 14, width: 28, height: 28)
            let ring = NSBezierPath(ovalIn: ringRect)
            NSColor.systemBlue.withAlphaComponent(0.9).setStroke()
            ring.lineWidth = 2.5
            ring.stroke()

            // Live coordinate badge near cursor
            let cg = CoordinateConverter.currentCursorCG()
            let coordText = "X: \(Int(cg.x.rounded()))   Y: \(Int(cg.y.rounded()))"
            drawPill(
                text: coordText,
                at: NSPoint(
                    x: min(max(mouseLocal.x + 20, 16), bounds.width - 170),
                    y: min(max(mouseLocal.y - 38, 16), bounds.height - 44)
                ),
                fontSize: 13,
                weight: .semibold
            )
        }

        // Top-center instruction banner
        if isPrimary || NSScreen.screens.count == 1 {
            let banner = "Hacé clic donde querés programar el autoclic  ·  ESC para cancelar"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let size = (banner as NSString).size(withAttributes: attrs)
            let pillWidth = size.width + 36
            let pillHeight: CGFloat = 42
            let pillRect = NSRect(
                x: (bounds.width - pillWidth) / 2,
                y: bounds.height - 96,
                width: pillWidth,
                height: pillHeight
            )
            let path = NSBezierPath(roundedRect: pillRect, xRadius: 21, yRadius: 21)
            NSColor.black.withAlphaComponent(0.82).setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.22).setStroke()
            path.lineWidth = 1
            path.stroke()

            (banner as NSString).draw(
                at: NSPoint(x: pillRect.minX + 18, y: pillRect.minY + (pillHeight - size.height) / 2),
                withAttributes: attrs
            )
        }
    }

    private func drawPill(text: String, at origin: NSPoint, fontSize: CGFloat, weight: NSFont.Weight) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: weight),
            .foregroundColor: NSColor.white
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let rect = NSRect(x: origin.x, y: origin.y, width: size.width + 20, height: size.height + 12)
        let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        NSColor.black.withAlphaComponent(0.82).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.2).setStroke()
        path.lineWidth = 1
        path.stroke()
        (text as NSString).draw(at: NSPoint(x: rect.minX + 10, y: rect.minY + 6), withAttributes: attrs)
    }
}

// MARK: - Non-Interactive On-Screen Target Reticle

@MainActor
final class TargetMarkerController {
    private var window: OverlayWindow?
    private var markerView: TargetMarkerView?

    func update(visible: Bool, cgPoint: CGPoint, isRunning: Bool) {
        guard visible else {
            hide()
            return
        }

        let size: CGFloat = 46
        let appKitCenter = CoordinateConverter.cgToAppKit(cgPoint)
        let frame = NSRect(
            x: appKitCenter.x - size / 2,
            y: appKitCenter.y - size / 2,
            width: size,
            height: size
        )

        if window == nil {
            let win = OverlayWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.level = .statusBar
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.ignoresMouseEvents = true
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

            let view = TargetMarkerView(frame: NSRect(origin: .zero, size: frame.size))
            win.contentView = view
            window = win
            markerView = view
        }

        markerView?.isRunning = isRunning
        markerView?.needsDisplay = true
        window?.setFrame(frame, display: true)
        window?.orderFrontRegardless()
    }

    func pulse() {
        markerView?.triggerPulse()
    }

    func hide() {
        window?.orderOut(nil)
    }
}

private final class TargetMarkerView: NSView {
    var isRunning: Bool = false
    private var isPulsing: Bool = false

    func triggerPulse() {
        isPulsing = true
        needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.isPulsing = false
            self?.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let color: NSColor = isRunning ? .systemGreen : .systemRed

        // Outer translucent halo on pulse
        if isPulsing {
            let pulseRect = bounds.insetBy(dx: 3, dy: 3)
            let pulsePath = NSBezierPath(ovalIn: pulseRect)
            color.withAlphaComponent(0.32).setFill()
            pulsePath.fill()
        }

        // Main reticle ring
        let ringRect = bounds.insetBy(dx: 9, dy: 9)
        let ring = NSBezierPath(ovalIn: ringRect)
        color.withAlphaComponent(0.95).setStroke()
        ring.lineWidth = isPulsing ? 3.0 : 2.2
        ring.stroke()

        // Crosshair ticks
        let tickPath = NSBezierPath()
        tickPath.move(to: NSPoint(x: center.x - 18, y: center.y))
        tickPath.line(to: NSPoint(x: center.x - 8, y: center.y))
        tickPath.move(to: NSPoint(x: center.x + 8, y: center.y))
        tickPath.line(to: NSPoint(x: center.x + 18, y: center.y))
        tickPath.move(to: NSPoint(x: center.x, y: center.y - 18))
        tickPath.line(to: NSPoint(x: center.x, y: center.y - 8))
        tickPath.move(to: NSPoint(x: center.x, y: center.y + 8))
        tickPath.line(to: NSPoint(x: center.x, y: center.y + 18))
        color.withAlphaComponent(0.9).setStroke()
        tickPath.lineWidth = 1.8
        tickPath.stroke()

        // Center dot
        let dotRect = NSRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)
        let dot = NSBezierPath(ovalIn: dotRect)
        color.setFill()
        dot.fill()
    }
}
