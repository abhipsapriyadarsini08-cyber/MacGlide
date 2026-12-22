import Foundation
import Combine
import Darwin
import CoreGraphics
import AppKit

// MARK: - Private multitouch structures (layout verified by the spike)

typealias MTDeviceRef = UnsafeMutableRawPointer
typealias MTContactCallback = @convention(c) (MTDeviceRef?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

struct MTPoint { var x: Float; var y: Float }
struct MTVector { var pos: MTPoint; var vel: MTPoint }
struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalized: MTVector
    var size: Float
    var zero1: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var mm: MTVector
    var zero2: (Int32, Int32)
    var unknown2: Float
}

// MARK: - Edge zones

enum Edge: Hashable {
    case left
    case right

    var name: String { self == .left ? "Left" : "Right" }

    // Trackpad x runs from 0 (left) to 1 (right). These limits can be tuned later.
    func contains(_ x: Float) -> Bool {
        switch self {
        case .left: return x < 0.12
        case .right: return x > 0.88
        }
    }
}

// MARK: - Gesture manager

final class GestureManager: ObservableObject {

    static let shared = GestureManager()

    private static let volumeKey = "volumeOn"
    private static let brightnessKey = "brightnessOn"

    // Master switch: true while trackpad processing is running. Always starts off.
    @Published private(set) var isOn = false

    // Per-controller switches. Saved to UserDefaults whenever they change.
    @Published var volumeOn: Bool {
        didSet { UserDefaults.standard.set(volumeOn, forKey: Self.volumeKey) }
    }

    @Published var brightnessOn: Bool {
        didSet { UserDefaults.standard.set(brightnessOn, forKey: Self.brightnessKey) }
    }

    @Published private(set) var status = "MacGlide is off"
    @Published private(set) var detail = ""

    private typealias CreateFn = @convention(c) () -> MTDeviceRef?
    private typealias RegisterFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
    private typealias StartFn = @convention(c) (MTDeviceRef, Int32) -> Void
    private typealias StopFn = @convention(c) (MTDeviceRef) -> Void

    private var createDeviceFn: CreateFn?
    private var registerFn: RegisterFn?
    private var startDeviceFn: StartFn?
    private var stopDeviceFn: StopFn?

    private var device: MTDeviceRef?
    private var frameCount = 0
    private var eventCount = 0

    // Per-edge tracking
    private var lastY: [Edge: Float] = [:]
    private var accumulated: [Edge: Float] = [:]
    private var settleCount: [Edge: Int] = [:]
    private var lastMovement: [Edge: (direction: String, time: Date)] = [:]
    private var lastAction: [Edge: String] = [:]
    private let holdSeconds: TimeInterval = 0.5

    // Finger count from the previous frame, used to detect a finger lifting
    private var lastTouchCount = 0

    // Tuning. Raise a value to make that part less sensitive.
    private let settleFrames = 3               // frames a finger must stay on the edge before it controls
    private let deadzone: Float = 0.002        // movement smaller than this per frame is ignored
    private let maxStep: Float = 0.03          // largest movement counted in one frame
    private let volumeSensitivity: Float = 0.6 // 1.0 = full speed
    private let volumeThreshold: Float = 0.003 // accumulated movement needed before volume changes
    private let brightnessStep: Float = 1.0 / 16.0

    // Pointer lock state, and the safety timer that releases it when data stops.
    private var pointerFrozen = false
    private var lastFrameTime = Date.distantPast
    private var watchdog: Timer?
    private let staleSeconds: TimeInterval = 0.4

    private init() {
        // Restore saved controller switches. Both default to on for a first launch.
        let defaults = UserDefaults.standard
        volumeOn = defaults.object(forKey: Self.volumeKey) as? Bool ?? true
        brightnessOn = defaults.object(forKey: Self.brightnessKey) as? Bool ?? true

        // Always start with the pointer free, in case a previous run left it locked
        releasePointer()

        // Release the pointer when the app quits
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.releasePointer()
        }

        // Release the pointer when MacGlide loses focus, such as when you open System Settings
        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.releasePointer()
        }

        guard let handle = dlopen(
            "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
            RTLD_NOW
        ) else {
            status = "MacGlide could not start: multitouch framework not found"
            return
        }
        createDeviceFn = Self.load(handle, "MTDeviceCreateDefault", CreateFn.self)
        registerFn = Self.load(handle, "MTRegisterContactFrameCallback", RegisterFn.self)
        startDeviceFn = Self.load(handle, "MTDeviceStart", StartFn.self)
        stopDeviceFn = Self.load(handle, "MTDeviceStop", StopFn.self)
    }

    private static func load<T>(_ handle: UnsafeMutableRawPointer, _ name: String, _ type: T.Type) -> T? {
        guard let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    // MARK: Master switch

    func setMaster(_ on: Bool) {
        if on {
            start()
        } else {
            stop()
        }
    }

    private func start() {
        guard !isOn else { return }
        guard let createDevice = createDeviceFn,
              let register = registerFn,
              let startDevice = startDeviceFn else {
            status = "MacGlide could not start: multitouch unavailable on this macOS version"
            return
        }
        guard let dev = createDevice() else {
            status = "MacGlide could not start: no trackpad found"
            return
        }
        device = dev
        resetState()
        register(dev, contactCallback)
        startDevice(dev, 0)
        isOn = true
        status = "MacGlide is on"

        lastFrameTime = Date()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.checkWatchdog()
        }
    }

    private func stop() {
        watchdog?.invalidate()
        watchdog = nil
        releasePointer()
        if let dev = device {
            stopDeviceFn?(dev)
        }
        device = nil
        isOn = false
        resetState()
        status = "MacGlide is off"
        detail = ""
    }

    private func resetState() {
        frameCount = 0
        eventCount = 0
        lastY.removeAll()
        accumulated.removeAll()
        settleCount.removeAll()
        lastMovement.removeAll()
        lastAction.removeAll()
        lastTouchCount = 0
    }

    // MARK: Pointer control

    // Always restores normal pointer movement
    private func releasePointer() {
        pointerFrozen = false
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    // Freezes or releases the pointer. Re-applies the freeze on every frame
    // while a finger is on an edge, so a delayed frame can't let the pointer go.
    private func setPointerFrozen(_ frozen: Bool) {
        pointerFrozen = frozen
        CGAssociateMouseAndMouseCursorPosition(frozen ? 0 : 1)
    }

    // If the trackpad has gone quiet, release the pointer rather than leaving it locked
    private func checkWatchdog() {
        guard pointerFrozen else { return }
        if Date().timeIntervalSince(lastFrameTime) > staleSeconds {
            releasePointer()
        }
    }

    // MARK: Trackpad input

    fileprivate func handleFrame(_ ptr: UnsafeMutableRawPointer?, count: Int) {
        var points: [(id: Int32, x: Float, y: Float)] = []
        if let ptr = ptr, count > 0 {
            let stride = MemoryLayout<MTTouch>.stride
            for i in 0..<count {
                let t = ptr.advanced(by: i * stride).assumingMemoryBound(to: MTTouch.self).pointee
                points.append((t.identifier, t.normalized.pos.x, t.normalized.pos.y))
            }
        }
        DispatchQueue.main.async {
            self.lastFrameTime = Date()
            self.evaluate(points)
        }
    }

    private func isEnabled(_ edge: Edge) -> Bool {
        edge == .left ? volumeOn : brightnessOn
    }

    private func evaluate(_ points: [(id: Int32, x: Float, y: Float)]) {
        guard isOn else { return }
        frameCount += 1

        // Only a finger lifting (fewer fingers than before) resets the baseline.
        // Fingers flicker in count while sliding, so ignoring increases keeps the motion smooth.
        let fingerLifted = points.count < lastTouchCount
        lastTouchCount = points.count

        // Freeze the pointer only while a finger is on an edge whose controller is enabled.
        let fingerOnActiveEdge = points.contains { p in
            (volumeOn && Edge.left.contains(p.x)) || (brightnessOn && Edge.right.contains(p.x))
        }
        setPointerFrozen(fingerOnActiveEdge)

        for edge in [Edge.left, Edge.right] {
            guard isEnabled(edge), let p = points.first(where: { edge.contains($0.x) }) else {
                lastY[edge] = nil
                accumulated[edge] = 0
                settleCount[edge] = 0
                continue
            }

            settleCount[edge, default: 0] += 1

            if fingerLifted {
                lastY[edge] = p.y
                accumulated[edge] = 0
                continue
            }

            if let previous = lastY[edge], settleCount[edge, default: 0] >= settleFrames {
                var delta = p.y - previous
                if abs(delta) < deadzone {
                    delta = 0
                }
                delta = min(max(delta, -maxStep), maxStep)

                if delta > 0 {
                    lastMovement[edge] = (direction: "up", time: Date())
                } else if delta < 0 {
                    lastMovement[edge] = (direction: "down", time: Date())
                }

                accumulated[edge, default: 0] += delta
                applyControl(for: edge)
            }
            lastY[edge] = p.y
        }

        var lines: [String] = []
        for edge in [Edge.left, Edge.right] {
            let action = edge == .left ? "volume" : "brightness"
            guard isEnabled(edge) else {
                lines.append("\(edge.name) \(action): off")
                continue
            }
            let present = points.first(where: { edge.contains($0.x) })
            var direction = "still"
            if let last = lastMovement[edge], Date().timeIntervalSince(last.time) < holdSeconds {
                direction = last.direction
            }
            let posText = present.map { String(format: "y %.2f", $0.y) } ?? "no finger"
            let applied = lastAction[edge] ?? "none yet"
            lines.append("\(edge.name) \(action): \(posText), \(direction), last \(applied)")
        }
        detail = lines.joined(separator: "\n") + "\nFrames: \(frameCount), events: \(eventCount)"
    }

    private func applyControl(for edge: Edge) {
        let acc = accumulated[edge] ?? 0

        switch edge {
        case .left:
            guard abs(acc) >= volumeThreshold else { return }
            guard let current = VolumeManager.getVolume() else {
                lastAction[edge] = "could not read volume"
                return
            }
            let target = min(max(current + acc * volumeSensitivity, 0), 1)
            let ok = VolumeManager.setVolume(target)
            accumulated[edge] = 0
            eventCount += 1
            if ok {
                let percent = Int((target * 100).rounded())
                lastAction[edge] = "volume \(percent)%"
                HUDManager.shared.show(symbol: "speaker.wave.2.fill", label: "Volume", percent: percent)
            } else {
                lastAction[edge] = "volume set failed"
            }

        case .right:
            var remaining = acc
            if abs(remaining) >= brightnessStep {
                let direction: Int = remaining > 0 ? 1 : -1
                if BrightnessManager.step(direction) {
                    remaining -= Float(direction) * brightnessStep
                    eventCount += 1
                    lastAction[edge] = (direction > 0 ? "up" : "down") + " step, " + BrightnessManager.describe()
                    HUDManager.shared.show(symbol: "sun.max.fill", label: "Brightness", percent: BrightnessManager.percent)
                }
            }
            accumulated[edge] = remaining
        }
    }
}

private let contactCallback: MTContactCallback = { _, touchesPtr, count, _, _ in
    GestureManager.shared.handleFrame(touchesPtr, count: Int(count))
    return 0
}
