import SwiftUI

struct ContentView: View {
    @ObservedObject private var gestures = GestureManager.shared
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: Binding(
                get: { gestures.isOn },
                set: { gestures.setMaster($0) }
            )) {
                Text("MacGlide")
                    .font(.title2.bold())
            }
            .toggleStyle(.switch)

            Divider()

            Toggle("Volume (left edge)", isOn: $gestures.volumeOn)
            Toggle("Brightness (right edge)", isOn: $gestures.brightnessOn)

            Toggle("Launch at login", isOn: Binding(
                get: { launchAtLogin },
                set: { newValue in
                    LaunchAtLogin.set(newValue)
                    launchAtLogin = LaunchAtLogin.isEnabled
                }
            ))

            Divider()

            Button("Test HUD") {
                let real = Int(((VolumeManager.getVolume() ?? 0) * 100).rounded())
                HUDManager.shared.show(symbol: "speaker.wave.2.fill", label: "Volume", percent: real)
            }

            Text(gestures.status)
                .font(.headline)

            Text(gestures.detail)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 440, height: 440)
    }
}
