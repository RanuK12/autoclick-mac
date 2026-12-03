import Foundation
import AppKit
import CoreGraphics
import ApplicationServices
import Carbon.HIToolbox

enum PositionMode: String, CaseIterable, Identifiable {
    case fixed = "Punto fijo"
    case cursor = "Cursor actual"
    var id: String { rawValue }
}

enum ClickType: String, CaseIterable, Identifiable {
    case left = "Izquierdo"
    case doubleLeft = "Doble clic"
    case right = "Derecho"
    var id: String { rawValue }
}

enum IntervalUnit: String, CaseIterable, Identifiable {
    case milliseconds = "ms"
    case seconds = "seg"
    case minutes = "min"
    var id: String { rawValue }

    var multiplierToSeconds: Double {
        switch self {
        case .milliseconds: return 0.001
        case .seconds: return 1.0
        case .minutes: return 60.0
        }
    }
}

enum LimitMode: String, CaseIterable, Identifiable {
    case duration = "Por tiempo"
    case count = "Por clics"
    case unlimited = "Hasta detener"
    var id: String { rawValue }
}

enum DurationUnit: String, CaseIterable, Identifiable {
    case seconds = "seg"
    case minutes = "min"
    case hours = "hs"
    var id: String { rawValue }

    var multiplierToSeconds: Double {
        switch self {
        case .seconds: return 1.0
        case .minutes: return 60.0
        case .hours: return 3600.0
        }
    }
}

@MainActor
final class AutoClickEngine: ObservableObject {
    // MARK: - User Settings
    @Published var positionMode: PositionMode = .fixed {
        didSet { savePrefs(); updateMarker() }
    }
    @Published var targetX: Int = 500 {
        didSet { savePrefs(); updateMarker() }
    }
    @Published var targetY: Int = 400 {
        didSet { savePrefs(); updateMarker() }
    }
    @Published var showMarker: Bool = true {
        didSet { savePrefs(); updateMarker() }
    }
    @Published var clickType: ClickType = .left {
        didSet { savePrefs() }
    }

    @Published var intervalValue: Double = 1.0 {
        didSet { savePrefs() }
    }
    @Published var intervalUnit: IntervalUnit = .seconds {
        didSet { savePrefs() }
    }

    @Published var limitMode: LimitMode = .duration {
        didSet { savePrefs() }
    }
    @Published var durationValue: Double = 30.0 {
        didSet { savePrefs() }
    }
    @Published var durationUnit: DurationUnit = .seconds {
        didSet { savePrefs() }
    }
    @Published var maxClicks: Int = 50 {
        didSet { savePrefs() }
    }
    @Published var startDelay: Int = 0 {
        didSet { savePrefs() }
    }
    @Published var alwaysOnTop: Bool = true {
        didSet { savePrefs() }
    }

    // MARK: - Runtime State
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var isCountingDown: Bool = false
    @Published private(set) var countdownRemaining: Int = 0
    @Published private(set) var isPickingPoint: Bool = false
    @Published private(set) var clicksPerformed: Int = 0
    @Published private(set) var elapsedSeconds: Double = 0
    @Published private(set) var hasAccessibilityPermission: Bool = false
    @Published private(set) var statusMessage: String = "Listo para iniciar"

    // MARK: - Internal Controllers
    private let picker = ScreenPickerController()
    private let marker = TargetMarkerController()
    private var clickTimer: DispatchSourceTimer?
    private var uiTimer: Timer?
    private var countdownTimer: Timer?
    private var permissionTimer: Timer?
    private var startTime: Date?

    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private let clickQueue = DispatchQueue(label: "com.ranuk.autoclick.engine", qos: .userInteractive)
    private var isLoadingPrefs = false

    // MARK: - Computed Helpers
    var intervalSeconds: Double {
        let raw = max(intervalValue, 0.001) * intervalUnit.multiplierToSeconds
        return max(raw, 0.02) // Floor at 20ms (50 clicks/sec) for system safety
    }

    var totalDurationSeconds: Double {
        max(durationValue, 1.0) * durationUnit.multiplierToSeconds
    }

    var progress: Double? {
        guard isRunning else { return nil }
        switch limitMode {
        case .duration:
            let total = totalDurationSeconds
            guard total > 0 else { return nil }
            return min(max(elapsedSeconds / total, 0), 1)
        case .count:
            let maxC = max(maxClicks, 1)
            return min(max(Double(clicksPerformed) / Double(maxC), 0), 1)
        case .unlimited:
            return nil
        }
    }

    var remainingText: String? {
        guard isRunning else { return nil }
        switch limitMode {
        case .duration:
            let rem = max(totalDurationSeconds - elapsedSeconds, 0)
            return formatTime(rem)
        case .count:
            let rem = max(maxClicks - clicksPerformed, 0)
            return "\(rem) clics restantes"
        case .unlimited:
            return formatTime(elapsedSeconds) + " transcurridos"
        }
    }

    // MARK: - Init
    init() {
        loadPrefs()
        refreshAccessibilityStatus()
        startPermissionPolling()
        installHotKeys()
        updateMarker()
    }

    deinit {
        if let hotKey = hotKeyRef {
            UnregisterEventHotKey(hotKey)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    // MARK: - Accessibility
    func refreshAccessibilityStatus() {
        hasAccessibilityPermission = AXIsProcessTrusted()
    }

    func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshAccessibilityStatus()
    }

    private func startPermissionPolling() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAccessibilityStatus()
            }
        }
    }

    // MARK: - Point Picking
    func pickPointOnScreen() {
        if isRunning || isCountingDown {
            stop()
        }
        isPickingPoint = true
        marker.hide()

        picker.beginPicking(
            onPick: { [weak self] point in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.targetX = Int(point.x.rounded())
                    self.targetY = Int(point.y.rounded())
                    self.positionMode = .fixed
                    self.isPickingPoint = false
                    self.statusMessage = "Punto fijado en (\(self.targetX), \(self.targetY))"
                    self.updateMarker()
                    self.marker.pulse()
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
            },
            onCancel: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isPickingPoint = false
                    self.updateMarker()
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
            }
        )
    }

    func updateMarker() {
        let shouldShow = showMarker && positionMode == .fixed && !isPickingPoint
        marker.update(
            visible: shouldShow,
            cgPoint: CGPoint(x: targetX, y: targetY),
            isRunning: isRunning
        )
    }

    // MARK: - Start / Stop
    func toggleStartStop() {
        if isRunning || isCountingDown {
            stop(reason: "Detenido por el usuario")
        } else {
            start()
        }
    }

    func start() {
        refreshAccessibilityStatus()
        guard hasAccessibilityPermission else {
            statusMessage = "Falta permiso de Accesibilidad"
            requestAccessibilityPermission()
            return
        }

        if isPickingPoint {
            picker.cleanup()
            isPickingPoint = false
        }

        stopTimersOnly()
        clicksPerformed = 0
        elapsedSeconds = 0

        if startDelay > 0 {
            isCountingDown = true
            countdownRemaining = startDelay
            statusMessage = "Iniciando en \(countdownRemaining)s... (ESC para cancelar)"
            countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
                Task { @MainActor [weak self] in
                    guard let self else { timer.invalidate(); return }
                    self.countdownRemaining -= 1
                    if self.countdownRemaining <= 0 {
                        timer.invalidate()
                        self.countdownTimer = nil
                        self.isCountingDown = false
                        self.beginClickingLoop()
                    } else {
                        self.statusMessage = "Iniciando en \(self.countdownRemaining)s... (ESC para cancelar)"
                    }
                }
            }
        } else {
            beginClickingLoop()
        }
    }

    private func beginClickingLoop() {
        isRunning = true
        startTime = Date()
        statusMessage = "Ejecutando autoclic (ESC o ⌘⇧S para frenar)"
        updateMarker()

        let interval = intervalSeconds
        let mode = positionMode
        let fixedPoint = CGPoint(x: targetX, y: targetY)
        let type = clickType
        let limit = limitMode
        let maxDuration = totalDurationSeconds
        let maxCount = max(maxClicks, 1)

        // UI update ticker (10Hz) for smooth elapsed/remaining display and exact duration stop
        uiTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning, let start = self.startTime else { return }
                self.elapsedSeconds = Date().timeIntervalSince(start)
                if limit == .duration && self.elapsedSeconds >= maxDuration {
                    self.stop(reason: "Finalizado (\(self.clicksPerformed) clics en \(self.formatTime(maxDuration)))")
                }
            }
        }

        // High-precision repeating timer for clicks
        let timer = DispatchSource.makeTimerSource(queue: clickQueue)
        timer.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in
            guard let self else { return }

            let clickPoint: CGPoint
            if mode == .fixed {
                clickPoint = fixedPoint
            } else {
                clickPoint = CGEvent(source: nil)?.location ?? fixedPoint
            }

            Self.performCGClick(at: clickPoint, type: type)

            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                self.clicksPerformed += 1
                if self.positionMode == .fixed && self.showMarker {
                    self.marker.pulse()
                }
                if limit == .count && self.clicksPerformed >= maxCount {
                    self.stop(reason: "Completados \(self.clicksPerformed) clics")
                }
            }
        }
        clickTimer = timer
        timer.resume()
    }

    func stop(reason: String = "Detenido") {
        let wasActive = isRunning || isCountingDown
        stopTimersOnly()
        isRunning = false
        isCountingDown = false
        countdownRemaining = 0
        if wasActive {
            statusMessage = reason
        }
        updateMarker()
    }

    private func stopTimersOnly() {
        clickTimer?.cancel()
        clickTimer = nil
        uiTimer?.invalidate()
        uiTimer = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    // MARK: - CoreGraphics Synthetic Click
    private nonisolated static func performCGClick(at point: CGPoint, type: ClickType) {
        let source = CGEventSource(stateID: .hidSystemState)

        // Move cursor smoothly to target first so hover states / target windows register properly
        if let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left) {
            move.post(tap: .cghidEventTap)
        }

        switch type {
        case .left:
            postClick(source: source, point: point, downType: .leftMouseDown, upType: .leftMouseUp, button: .left, clickState: 1)

        case .doubleLeft:
            postClick(source: source, point: point, downType: .leftMouseDown, upType: .leftMouseUp, button: .left, clickState: 1)
            usleep(28_000)
            postClick(source: source, point: point, downType: .leftMouseDown, upType: .leftMouseUp, button: .left, clickState: 2)

        case .right:
            postClick(source: source, point: point, downType: .rightMouseDown, upType: .rightMouseUp, button: .right, clickState: 1)
        }
    }

    private nonisolated static func postClick(
        source: CGEventSource?,
        point: CGPoint,
        downType: CGEventType,
        upType: CGEventType,
        button: CGMouseButton,
        clickState: Int64
    ) {
        if let down = CGEvent(mouseEventSource: source, mouseType: downType, mouseCursorPosition: point, mouseButton: button) {
            down.setIntegerValueField(.mouseEventClickState, value: clickState)
            down.post(tap: .cghidEventTap)
        }
        usleep(12_000)
        if let up = CGEvent(mouseEventSource: source, mouseType: upType, mouseCursorPosition: point, mouseButton: button) {
            up.setIntegerValueField(.mouseEventClickState, value: clickState)
            up.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Global Hotkeys (⌘⇧S toggle + ESC emergency stop)
    private func installHotKeys() {
        // 1. Carbon Global HotKey: Cmd + Shift + S
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let engine = Unmanaged<AutoClickEngine>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    engine.toggleStartStop()
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )

        let hotKeyID = EventHotKeyID(signature: 0x41434C4B, id: 1) // 'ACLK'
        RegisterEventHotKey(
            UInt32(kVK_ANSI_S),
            UInt32(cmdKey | shiftKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        // 2. Global + Local ESC failsafe to stop immediately
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // ESC
                Task { @MainActor [weak self] in
                    guard let self, self.isRunning || self.isCountingDown else { return }
                    self.stop(reason: "Detenido con ESC")
                }
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor [weak self] in
                    guard let self, self.isRunning || self.isCountingDown else { return }
                    self.stop(reason: "Detenido con ESC")
                }
            }
            return event
        }
    }

    // MARK: - Formatting & Persistence
    func formatTime(_ seconds: Double) -> String {
        let total = Int(ceil(seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%dh %02dm %02ds", h, m, s)
        } else if m > 0 {
            return String(format: "%dm %02ds", m, s)
        } else {
            return "\(s)s"
        }
    }

    private func loadPrefs() {
        isLoadingPrefs = true
        defer { isLoadingPrefs = false }
        let d = UserDefaults.standard

        if let raw = d.string(forKey: "positionMode"), let val = PositionMode(rawValue: raw) {
            positionMode = val
        }
        if d.object(forKey: "targetX") != nil {
            targetX = d.integer(forKey: "targetX")
            targetY = d.integer(forKey: "targetY")
        } else if let screen = NSScreen.screens.first {
            targetX = Int(screen.frame.width / 2)
            targetY = Int(screen.frame.height / 2)
        }
        if d.object(forKey: "showMarker") != nil {
            showMarker = d.bool(forKey: "showMarker")
        }
        if let raw = d.string(forKey: "clickType"), let val = ClickType(rawValue: raw) {
            clickType = val
        }
        if d.object(forKey: "intervalValue") != nil {
            intervalValue = max(d.double(forKey: "intervalValue"), 0.1)
        }
        if let raw = d.string(forKey: "intervalUnit"), let val = IntervalUnit(rawValue: raw) {
            intervalUnit = val
        }
        if let raw = d.string(forKey: "limitMode"), let val = LimitMode(rawValue: raw) {
            limitMode = val
        }
        if d.object(forKey: "durationValue") != nil {
            durationValue = max(d.double(forKey: "durationValue"), 1)
        }
        if let raw = d.string(forKey: "durationUnit"), let val = DurationUnit(rawValue: raw) {
            durationUnit = val
        }
        if d.object(forKey: "maxClicks") != nil {
            maxClicks = max(d.integer(forKey: "maxClicks"), 1)
        }
        if d.object(forKey: "startDelay") != nil {
            startDelay = d.integer(forKey: "startDelay")
        }
        if d.object(forKey: "alwaysOnTop") != nil {
            alwaysOnTop = d.bool(forKey: "alwaysOnTop")
        }
    }

    private func savePrefs() {
        guard !isLoadingPrefs else { return }
        let d = UserDefaults.standard
        d.set(positionMode.rawValue, forKey: "positionMode")
        d.set(targetX, forKey: "targetX")
        d.set(targetY, forKey: "targetY")
        d.set(showMarker, forKey: "showMarker")
        d.set(clickType.rawValue, forKey: "clickType")
        d.set(intervalValue, forKey: "intervalValue")
        d.set(intervalUnit.rawValue, forKey: "intervalUnit")
        d.set(limitMode.rawValue, forKey: "limitMode")
        d.set(durationValue, forKey: "durationValue")
        d.set(durationUnit.rawValue, forKey: "durationUnit")
        d.set(maxClicks, forKey: "maxClicks")
        d.set(startDelay, forKey: "startDelay")
        d.set(alwaysOnTop, forKey: "alwaysOnTop")
    }
}
