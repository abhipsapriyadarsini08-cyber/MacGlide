# MacGlide

MacGlide is a macOS menu bar app for Apple Silicon MacBooks. It turns the edges of the trackpad into controls, so you can change volume and brightness by sliding a finger along the left or right edge instead of using keyboard keys or Control Centre.

- **Left edge:** slide up to raise the volume, down to lower it.
- **Right edge:** slide up to raise the brightness, down to lower it.

While a finger is on an active edge, the pointer stays still, so sliding doesn't move the cursor. Lifting the finger restores normal pointer movement.

Each change shows a small HUD in the middle of the screen with the new level.

![MacGlide HUD](hud.png)

---

## Table of contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Permissions](#permissions)
- [Using MacGlide](#using-macglide)
- [Launch at login](#launch-at-login)
- [Tuning the feel](#tuning-the-feel)
- [How it works](#how-it-works)
- [Project structure](#project-structure)
- [Known limits](#known-limits)
- [Troubleshooting](#troubleshooting)
- [Debug output](#debug-output)
- [Privacy](#privacy)
- [License](#license)

---

## Features

- **Edge volume control:** slide on the left edge to change the system output volume.
- **Edge brightness control:** slide on the right edge to change the built-in display brightness.
- **Pointer freeze:** while a finger is on an active edge, the cursor doesn't move.
- **Floating HUD:** shows the volume or brightness percentage after each change, then fades.
- **Master switch:** turns all trackpad processing on or off. It always starts off, so MacGlide never controls the trackpad until you turn it on.
- **Per-control switches:** volume and brightness can be turned on or off separately. These choices are saved between launches.
- **Menu bar icon:** a hand icon that shows whether MacGlide is on, with the same switches, plus Open and Quit.
- **Launch at login:** an option in the main window that starts MacGlide when you log in.

---

## Requirements

- An Apple Silicon MacBook. Tested on MacBook Air M2 running macOS 27.2.
- Xcode 27.x, with the macOS platform installed.
- An Apple ID added in Xcode under **Xcode > Settings > Accounts**. A free Personal Team is enough.

MacGlide is built for personal use. It uses private Apple frameworks, so it can't be submitted to the App Store.

---

## Installation

### Build and run from Xcode

1. Clone the repository:

   ```
   git clone https://github.com/YOUR-USERNAME/MacGlide.git
   cd MacGlide
   ```

2. Open `MacGlide.xcodeproj` in Xcode.
3. Select the **MacGlide** target, then open **Signing & Capabilities**.
4. Turn on **Automatically manage signing** and choose your **Personal Team** from the Team menu.
5. If **App Sandbox** is listed, remove it with the − button. The sandbox blocks trackpad and display access.
6. Press **⌘R** to build and run.

After it runs, the hand icon appears in the menu bar.

### Install a copy in Applications

Run from Xcode while developing, then copy the built app to Applications for daily use:

1. In Xcode, choose **Product > Show Build Folder in Finder**.
2. Open **Products > Debug** and copy **MacGlide.app** to your **Applications** folder.
3. Open the copy from Applications.

Use the Applications copy for launch at login, since Xcode's build folder isn't reliable at login.

---

## Permissions

MacGlide needs these permissions to work properly.

| Permission | Why it's needed | Where to set it |
|---|---|---|
| Accessibility | Lets the app respond to trackpad input and manage pointer behaviour, if macOS asks. | System Settings > Privacy & Security > Accessibility |
| Login Items | Starts MacGlide at login, if you turn that option on. | System Settings > General > Login Items |

If a permission prompt appears when you first run the app, click **Open System Settings**, then turn on the switch for MacGlide.

If MacGlide doesn't appear in a permission list, make sure you're running the same copy you approved. macOS ties permissions to the app's bundle identifier and signature, so rebuilding or moving the app can require approving it again.

---

## Using MacGlide

1. Click the **hand icon** in the menu bar.
2. Turn on **MacGlide** in the menu. The icon fills in when the app is active.
3. Slide a finger along an edge:
   - **Left edge:** the volume changes and the HUD shows the new level.
   - **Right edge:** the brightness changes and the HUD shows the estimated level.
4. Lift your finger. Movement stops, and the pointer works normally again.

### Turning controls on or off

In the menu bar or the main window, turn **Volume (left edge)** or **Brightness (right edge)** off to disable that edge. The other edge keeps working. Turning the master switch off stops all trackpad control and releases the pointer.

### The main window

The main window contains:

- The master switch.
- The volume and brightness switches.
- The **Launch at login** switch.
- A **Test HUD** button, which shows the HUD with your current volume without touching the trackpad.
- Status text that shows the current state of each edge, when it last moved, and how many changes have been applied.

Closing the window doesn't quit the app. Use **Quit MacGlide** in the menu bar to stop it.

---

## Launch at login

1. Copy MacGlide.app to **Applications** and open it once.
2. In the main window, turn on **Launch at login**.
3. Check that the app is listed under **System Settings > General > Login Items**, under "Open at Login". It should point to the Applications copy.

After logging out and back in, the hand icon should appear in the menu bar without you opening the app. The master switch still starts off, so turn it on from the menu when you want to use the trackpad.

To disable this, turn off **Launch at login** in the main window, or remove MacGlide from Login Items.

---

## Tuning the feel

The settings that control how sensitive the edges are are at the top of the **Tuning** section in `GestureManager.swift`:

| Setting | Default | Effect |
|---|---|---|
| `settleFrames` | 3 | How many frames a finger must stay on the edge before it controls anything. Raise it if controls start too eagerly. |
| `deadzone` | 0.002 | Movement smaller than this per frame is ignored. Raise it if small unintended movements register. |
| `maxStep` | 0.03 | The largest movement counted in one frame. Lower it to limit sudden jumps. |
| `volumeSensitivity` | 0.6 | How much a slide changes the volume. Higher is faster. |
| `volumeThreshold` | 0.003 | Accumulated movement needed before the volume changes. |
| `brightnessStep` | 1/16 | Brightness change per step. macOS uses 16 steps. |

The edge widths are set in `Edge.contains`:

- Left edge: x less than 0.12.
- Right edge: x greater than 0.88.

Trackpad x runs from 0 at the left to 1 at the right. Make the values larger to widen an edge, or smaller to narrow it.

After changing any value, save with ⌘S, clean with ⇧⌘K, and run with ⌘R.

---

## How it works

1. **Trackpad input.** `GestureManager` loads Apple's `MultitouchSupport` framework at runtime and registers a callback that receives every trackpad frame. Each frame gives the position of each finger as x and y values from 0 to 1.
2. **Edge detection.** Fingers in the left or right zone are tracked separately. A finger must stay in the zone for a few frames before it controls anything, which prevents accidental triggers.
3. **Movement.** The change in y between frames is measured, ignored if it's inside the deadzone, capped at `maxStep`, and added to an accumulator for that edge.
4. **Volume.** `VolumeManager` reads the current output volume through CoreAudio, adds the accumulated change scaled by `volumeSensitivity`, clamps the result between 0 and 1, and sets it. The HUD shows the level read back from macOS.
5. **Brightness.** `BrightnessManager` sets the built-in display brightness through Apple's `DisplayServices` framework. Each 1/16 of accumulated movement sends one step, with a short minimum interval between steps. The displayed percentage is an estimate because macOS doesn't report the current value to apps.
6. **Pointer freeze.** While a finger is on an enabled edge, `CGAssociateMouseAndMouseCursorPosition` is set to 0, which stops the cursor from following the trackpad. The freeze is released when no finger is on an enabled edge, when data stops for 0.4 seconds, when the app loses focus, when the master switch goes off, and when the app quits.
7. **Finger lifts.** When a finger is lifted, the baseline for that edge is reset, so lifting never moves the volume or brightness.
8. **Settings.** The volume and brightness switches are saved in `UserDefaults`.
9. **Launch at login.** `LaunchAtLogin` uses `SMAppService` to register or unregister the app as a login item.

---

## Project structure

| File | Purpose |
|---|---|
| `MacGlideApp.swift` | App entry point. Creates the main window and the menu bar item, and keeps the app running when the window closes. |
| `ContentView.swift` | Main window: master switch, edge switches, launch at login, Test HUD button, and status text. |
| `GestureManager.swift` | Reads trackpad frames, detects edge movement, applies volume and brightness changes, freezes and releases the pointer, and saves switch settings. |
| `VolumeManager.swift` | Reads and sets the system output volume through CoreAudio. |
| `BrightnessManager.swift` | Sets the built-in display brightness through DisplayServices and keeps the estimated level. |
| `HUDManager.swift` | Shows the floating volume or brightness panel and hides it after about 1.5 seconds. |
| `LaunchAtLogin.swift` | Registers or unregisters MacGlide as a login item. |

---

## Known limits

- **Private frameworks.** MultitouchSupport and DisplayServices are private Apple frameworks. They work on the tested macOS version, but a future macOS update can change or remove them. The app can't be submitted to the App Store.
- **Brightness is estimated.** macOS doesn't report the current display brightness to apps. The percentage shown is an estimate that starts at 50% when the app launches.
- **Built-in display only.** Brightness control targets the built-in display. External monitors aren't controlled.
- **Scrolling.** Two-finger scrolling on the edges still scrolls the page. Only the pointer is frozen.
- **Edge widths are fixed.** The edge zones are set in code rather than in the app's settings.

---

## Troubleshooting

**The pointer stays frozen.**
Turn the master switch off or quit the app. Logging out and back in also resets the pointer.

**Nothing happens when I slide on an edge.**
- Check that the master switch is on.
- Check that the edge's switch is on (volume for the left edge, brightness for the right edge).
- Slide from the edge into the middle slowly. The control needs a few frames on the edge before it responds.

**Volume changes but the HUD doesn't appear.**
Click **Test HUD** in the main window. If the HUD doesn't appear, check the Xcode console for `EC: HUD` lines.

**Brightness doesn't change.**
- Check the Xcode console for `EC: set brightness` lines. A status of `0` means macOS accepted the change.
- If the line says `DisplayServices set function not found`, the private framework isn't available on this macOS version.
- A non-zero status means macOS rejected the change, which usually follows a macOS update.

**The cursor jumps or drifts during a slide.**
Raise `deadzone` slightly, or lower `maxStep`. Then check that the freeze happens as expected.

**The hand icon doesn't appear after login.**
- Check **System Settings > General > Login Items** and confirm the entry points to the Applications copy.
- Turn **Launch at login** off and on again in the main window, then log out and back in.

**Xcode shows signing errors.**
Make sure **Automatically manage signing** is on and a Personal Team is selected. If the Keychain asks for permission to use the signing key, enter your Mac login password and click **Always Allow**.

**Permissions reset after a rebuild.**
Remove MacGlide from the permission list, rebuild, and approve it again. Running a copy from Applications keeps the permission more stable than running from Xcode's build folder.

---

## Debug output

MacGlide prints messages starting with `EC:` to the Xcode console. These show the current state, each volume and brightness change, and HUD updates. They're useful for diagnosing problems and can stay in the code. You can remove them from the source once everything works.

Useful lines include:

- `EC: HUD show Volume 50%`: a volume change was applied.
- `EC: set brightness 37% on display 1, status 0`: a brightness change was accepted by macOS.
- `EC: brightness set failed`: macOS rejected a brightness change.

---

## Privacy

MacGlide doesn't record keystrokes, store trackpad movement, or send any data over the network. Its only saved data is the volume and brightness switch settings, stored locally in `UserDefaults`.

---

## License

Add your chosen license here, for example MIT. If you haven't chosen one yet, leave this section as a placeholder.
