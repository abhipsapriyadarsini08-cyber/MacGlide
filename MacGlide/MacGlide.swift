import SwiftUI
import AppKit
import ApplicationServices
import Combine

@main
struct MacGlideApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("MacGlide", id: "main") {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem?
    private var masterItem: NSMenuItem?
    private var volumeItem: NSMenuItem?
    private var brightnessItem: NSMenuItem?
    private var cancellables = Set<AnyCancellable>()

    // Keep running in the background when the main window is closed
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        requestAccessibilityIfNeeded()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem?.menu = buildMenu()
        refresh()

        // Update the icon and checkmarks whenever a switch changes, from anywhere
        let g = GestureManager.shared
        Publishers.CombineLatest3(g.$isOn, g.$volumeOn, g.$brightnessOn)
            .sink { [weak self] _ in
                self?.refresh()
            }
            .store(in: &cancellables)
    }

    // Asks macOS for Accessibility permission. This adds MacGlide to the
    // Accessibility list and shows the permission prompt if it isn't granted yet.
    private func requestAccessibilityIfNeeded() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        print("EC: accessibility trusted: \(trusted)")
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let master = NSMenuItem(title: "MacGlide", action: #selector(toggleMaster), keyEquivalent: "")
        let volume = NSMenuItem(title: "Volume (left edge)", action: #selector(toggleVolume), keyEquivalent: "")
        let brightness = NSMenuItem(title: "Brightness (right edge)", action: #selector(toggleBrightness), keyEquivalent: "")
        for item in [master, volume, brightness] {
            item.target = self
            menu.addItem(item)
        }
        masterItem = master
        volumeItem = volume
        brightnessItem = brightness

        menu.addItem(.separator())

        let open = NSMenuItem(title: "Open MacGlide", action: #selector(openMainWindow), keyEquivalent: "o")
        open.target = self
        menu.addItem(open)

        let quit = NSMenuItem(title: "Quit MacGlide", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    private func refresh() {
        let g = GestureManager.shared
        masterItem?.state = g.isOn ? .on : .off
        volumeItem?.state = g.volumeOn ? .on : .off
        brightnessItem?.state = g.brightnessOn ? .on : .off

        let symbol = g.isOn ? "hand.raised.fill" : "hand.raised"
        statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "MacGlide")
    }

    @objc private func toggleMaster() {
        GestureManager.shared.setMaster(!GestureManager.shared.isOn)
    }

    @objc private func toggleVolume() {
        GestureManager.shared.volumeOn.toggle()
    }

    @objc private func toggleBrightness() {
        GestureManager.shared.brightnessOn.toggle()
    }

    @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.title == "MacGlide" }?.makeKeyAndOrderFront(nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
