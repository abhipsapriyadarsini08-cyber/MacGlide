import AppKit

enum BrightnessManager {

    private typealias SetFn = @convention(c) (UInt32, Float) -> Int32

    private static let totalSteps = 16
    private static let minInterval: TimeInterval = 0.03
    private static var lastSent = Date.distantPast

    // Our estimate of brightness (0.0 to 1.0). macOS doesn't report it back here.
    private static var level: Float = 0.5

    private static let setFn: SetFn? = {
        guard let handle = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
            RTLD_NOW
        ), let symbol = dlsym(handle, "DisplayServicesSetBrightness") else {
            print("EC: DisplayServices set function not found")
            return nil
        }
        return unsafeBitCast(symbol, to: SetFn.self)
    }()

    static var percent: Int {
        Int((level * 100).rounded())
    }

    // The built-in display only
    private static func builtinDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return ids.filter { CGDisplayIsBuiltin($0) != 0 }
    }

    // Sets the built-in display brightness and prints the status code
    private static func write(_ value: Float) -> Bool {
        guard let set = setFn else { return false }
        var accepted = false
        for id in builtinDisplays() {
            let status = set(id, value)
            print("EC: set brightness \(Int(value * 100))% on display \(id), status \(status)")
            if status == 0 { accepted = true }
        }
        return accepted
    }

    // Used by the trackpad: one step up (+1) or down (-1)
    @discardableResult
    static func step(_ direction: Int) -> Bool {
        guard Date().timeIntervalSince(lastSent) >= minInterval else { return false }
        lastSent = Date()
        let target = min(max(level + Float(direction) / Float(totalSteps), 0), 1)
        if write(target) {
            level = target
            return true
        }
        return false
    }

    // Used by the buttons: moves by an exact number of steps
    static func adjust(_ delta: Int) {
        let target = min(max(level + Float(delta) / Float(totalSteps), 0), 1)
        if write(target) {
            level = target
        }
        lastSent = Date()
    }

    static func setToHalf() {
        if write(0.5) {
            level = 0.5
        }
        lastSent = Date()
    }

    static func describe() -> String {
        "about \(percent)%"
    }
}
