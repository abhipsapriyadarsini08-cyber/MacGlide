import AppKit
import SwiftUI
import Combine

final class HUDState: ObservableObject {
    @Published var symbol = "speaker.wave.2.fill"
    @Published var label = "Volume"
    @Published var percent = 0
}

struct HUDView: View {
    @ObservedObject var state: HUDState

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: state.symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.white)

            ProgressView(value: Double(state.percent), total: 100)
                .progressViewStyle(.linear)
                .tint(.white)
                .frame(width: 180)

            Text("\(state.label) \(state.percent)%")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: 260, height: 150)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(red: 0.12, green: 0.12, blue: 0.14))
        )
    }
}

final class HUDManager {

    static let shared = HUDManager()

    private let state = HUDState()
    private var panel: NSPanel?
    private var hideTimer: Timer?

    // Shows the HUD with the given level, then hides it after a short pause
    func show(symbol: String, label: String, percent: Int) {
        print("EC: HUD show \(label) \(percent)%")

        state.symbol = symbol
        state.label = label
        state.percent = percent

        let p = panel ?? makePanel()
        panel = p
        position(p)
        p.orderFrontRegardless()
        print("EC: HUD frame \(p.frame), visible \(p.isVisible)")

        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.panel?.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 150),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        p.isReleasedWhenClosed = false
        p.level = .statusBar
        p.hidesOnDeactivate = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = NSHostingView(rootView: HUDView(state: state))
        return p
    }

    // Centres the HUD in the middle of the main screen
    private func position(_ p: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let f = screen.frame
        let origin = NSPoint(x: f.midX - 130, y: f.midY - 75)
        p.setFrame(NSRect(origin: origin, size: NSSize(width: 260, height: 150)), display: true)
    }
}
