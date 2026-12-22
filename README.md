# MacGlide

MacGlide is a macOS menu bar app for Apple Silicon MacBooks. It turns the trackpad edges into controls:

- **Left edge:** slide up or down to change the system volume.
- **Right edge:** slide up or down to change the display brightness.

While a finger is on an active edge, the pointer is held still. Lifting the finger restores normal pointer movement.

## Features

- Master on/off switch. It starts off every launch.
- Separate volume and brightness switches, saved between launches.
- Menu bar icon with the same switches, plus Open and Quit.
- A floating HUD that shows the level while you slide.
- Launch at login, set in the main window.

## Requirements

- Apple Silicon MacBook, tested on MacBook Air M2 with macOS 27.2.
- Xcode 27.x and an Apple ID added in Xcode (a free Personal Team is enough).

## Setup

1. Open `MacGlide.xcodeproj` in Xcode.
2. Select the MacGlide target, then **Signing & Capabilities**. Turn on **Automatically manage signing** and choose your Personal Team.
3. Remove **App Sandbox** if it's listed.
4. Press **⌘R** to run.

## Permissions

- **Accessibility:** allow it if macOS asks, under **System Settings > Privacy & Security > Accessibility**.
- **Launch at login:** copy the app to Applications, turn on the switch in the main window, then check **System Settings > General > Login Items**.

## Known limits

- MultitouchSupport and DisplayServices are private Apple frameworks. A future macOS update can break them, and the app can't go on the App Store.
- macOS doesn't report the current brightness to apps, so the percentage is an estimate that starts at 50%.
- Two-finger scrolling on the edges still scrolls the page. Only the pointer is frozen.

## Troubleshooting

- **Pointer stays frozen:** turn the master switch off or quit the app.
- **Brightness doesn't change:** check the Xcode console for `EC: set brightness` lines.
- **No menu bar icon after login:** check the Login Items entry points to the Applications copy.
