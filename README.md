# Mac Touch Monitor

Use a USB touchscreen as an input device for an external Mac display. Tap a point on the screen to click there, even when the pointer starts on another monitor.

Mac Touch Monitor runs in the menu bar and uses SwiftUI, AppKit, IOKit, and Core Graphics. It runs in userspace without root access, kernel extensions, or changes to System Integrity Protection.

**Hardware support:** The built-in profile targets the UPERFECT J1. Other USB touchscreens need a compatible [device profile](#device-profiles). One touchscreen can be active at a time. Mirrored displays and pen input are unsupported.

## Build and install

Requires macOS 13 or later and the Xcode Command Line Tools. Connect both the video signal and the touchscreen's USB data connection. Quit any running copy of Mac Touch Monitor before updating.

From the repository root, run the following commands.

```sh
make test
make install
open "$HOME/Applications/Mac Touch Monitor.app"
```

Use `make app` to build without installing. The build targets the local CPU architecture and uses ad hoc signing. The app is not notarized. After rebuilding, macOS may require you to remove the previous entry and grant access to the new copy.

## Set up touch input

1. Click the display icon in the menu bar. Open **Input Monitoring** and **Accessibility** and allow Mac Touch Monitor in each panel. Input Monitoring enables USB input capture. Accessibility allows the app to send pointer and zoom events and select Spaces in Mission Control.
2. If the app is missing from a permissions list, click **Show in Finder** and drag the app into that list. Click **Reconnect**. If permissions still appear inactive, quit and reopen the same installed copy.
3. Check **Target display**. The J1 profile can match the display by vendor and model. You can also select it by resolution, scale, and desktop origin. The app remembers the display UUID.
4. Leave **Enable touch** off until the panel shows **Touchscreen connected · Exclusive HID**. Touch the center and corners and check the coordinates. Use **Calibration** to adjust rotation and offsets in points.
5. Turn on **Enable touch**. Test on a blank document with the pointer initially on a different display. Each tap should produce one click on the touchscreen.
6. Optionally select **Open at login** and approve the login item in System Settings.

**Exclusive access stays active during diagnostics.** Turning off touch stops event injection. Quit the app to release the USB interface, including its emulated mouse and pen collections. If another driver owns the interface, quit it and reconnect.

### Upgrading from J1Touch

On first launch, Mac Touch Monitor tries to copy saved display, calibration, and gesture preferences. It starts with touch disabled. Each app has its own permissions and login item. While J1Touch is running, Mac Touch Monitor stays on standby. Quit J1Touch and click **Reconnect** to switch. Enable only one login item.

To uninstall, disable **Open at login**, quit the app, remove the app bundle, and revoke both permissions in System Settings.

## Gestures

| Gesture | Result |
| --- | --- |
| Tap or double-tap | Move the pointer on contact and click on release. Double-taps use the macOS double-click interval. |
| Drag | Move at least nine points to start dragging from the initial contact. Lift to release. |
| Press and hold | Right-click after 600 ms by default. Adjust the delay in **Gestures**. |
| Two-finger slide | Scroll vertically or horizontally based on the movement of the two fingers' midpoint. |
| Pinch, optional | Send zoom shortcuts to the active app. Support depends on its keyboard shortcuts and your keyboard layout. This does not generate native magnification events. |
| Three-finger or four-or-more-finger swipe | Move the fingers together along one axis for at least 65 points to trigger one action. Configure each direction in **Swipes**. |

Place both fingers before moving to scroll. A change in finger count can end a gesture. Lift all fingers before starting another. Touch and mouse drag share the system pointer.

### Directional swipes

Place three or four fingers on the display before moving them. Swipe straight up, down, left, or right and lift all fingers before the next gesture. The leading axis must cover at least 65 points and exceed the other axis by at least 25%. The panel shows the most recent direction and action.

| Direction | Three fingers | Four or more fingers |
| --- | --- | --- |
| Up | Mission Control | Show Desktop |
| Down | App Exposé | App Exposé |
| Left | Next Space | Next Space |
| Right | Previous Space | Previous Space |

Use **Swipes** to reassign each cell, choose **Off**, or restore these defaults. On upgrade, an explicitly disabled finger group stays disabled. A previous Mission Control binding maps to Up, Next Space to Left, and Previous Space to Right. The original preference keys remain available for rollback.

Directional swipes do not send keyboard shortcuts or change system bindings. The app opens the macOS Mission Control application through NSWorkspace. App Exposé and Show Desktop rely on its undocumented launch arguments. For Space navigation, the app reads the display layout from the system Spaces preferences and presses the adjacent thumbnail through Accessibility. Mission Control may appear briefly. These system details can change across macOS versions. If the app cannot identify the target, check the panel and select the Space manually.

Space navigation requires an adjacent Space on the touched display. It stops at the first and last Space. With two Spaces, Previous targets the first thumbnail and Next targets the second. With more Spaces, the app prefers the active Accessibility selection, then its last observed switch, then the saved system layout. The system layout can lag behind a manual switch. If the display has only one Space, add another desktop in Mission Control to test horizontal swipes.

### Scroll settings

In the **Scroll** tab, set the maximum gain between 1× and 3× (default 2×). Slow swipes stay at 1×. Gain increases gradually from 300 to 1600 points per second. The app smooths velocity estimates to reduce jitter between reports.

**Keep scrolling after lift-off** is enabled by default. The faster your fingers are moving across the screen when you release them, the longer the page keeps scrolling, up to 3.2 seconds. Slow movements and pauses before release produce no glide. Tap to stop without clicking, or swipe again to change direction. To restore linear scrolling, select 1× and disable momentum. The timer runs only during a glide and stops on app changes, sleep or disconnection.

## Device profiles

Check the device's HID descriptor and actual reports before importing a profile. Choose **Import JSON**, select the target display, and verify the coordinates before enabling touch. Changing profiles disables touch. **Use default profile** restores the J1 profile and its saved calibration.

The following example uses synthetic values for a two-contact device.

```json
{
  "name": "Example",
  "vendorID": 4660,
  "productID": 2,
  "product": "Touchscreen",
  "maxX": 4096,
  "maxY": 2048,
  "reportID": 9,
  "reportSize": 14,
  "slots": 2,
  "layout": "separate"
}
```

IDs are decimal. The USB product string must match exactly. The primary usage must be Digitizer / Touch Screen (13/4). The maximum input size must equal `reportSize`, including the report ID. Contacts start immediately after that ID. The last byte gives the contact count. Each axis is a little-endian UInt16 starting at zero. Profiles support 1–32 slots and reports up to 4096 bytes.

| Layout | Bytes per contact | Format |
| --- | --- | --- |
| `packed` | 5 | Contact ID in bits 0–5, tip switch in bit 6, then X and Y |
| `separate` | 6 | Tip switch in bit 0, contact ID in the second byte, then X and Y |

An optional `mouseID` enables the seven-byte absolute mouse fallback. Only the built-in profile requests the J1 feature reports. Devices that split contacts across multiple reports or use different layouts require parser changes. Passing synthetic tests does not establish compatibility with physical hardware.

## How it works

- **HIDDeviceManager** matches the selected USB device and opens it exclusively with IOHIDManager. The J1 reports `wcidtest`, VID `0x0712`, PID `0x0010`. The app requests feature reports 2 and 3 without writing to the device.
- **HIDReportParser** reads the J1's 56-byte report `0x04` with ten five-byte slots, scan time at bytes 51–54, and a final count. It ignores lifted contacts and rejects invalid frames. Absolute mouse report `0x05` provides one contact until the first valid digitizer report. The app then ignores mouse reports until reconnection to avoid duplicate input.
- **DisplayMapper** scales the device range (2880 × 1620 for the J1) into global display points, applies rotation and calibration, and clamps the result to the display. It supports negative origins and avoids scaling Retina coordinates twice.
- **TouchStateMachine** and **GestureRecognizer** track contact IDs, timing, midpoint movement, and span. **EventInjector** posts the resulting Core Graphics events.
- **Controller** refreshes capture on wake or display changes and releases an active drag on disconnect. **SettingsManager** stores local preferences. **Diagnostics** exposes permission status, report counts, and coordinates.

## Verify on hardware

`make test` runs checks for profiles, parsing, coordinate mapping, and gestures using synthetic inputs and J1 samples. It cannot verify macOS event delivery.

For a physical test on the J1, run the target window below. It shows five targets and reports events received by its own window. Option-click to close it or wait seven minutes.

```sh
mkdir -p .build
swiftc Tools/Targets.swift -o .build/targets
.build/targets
```

Check the center, corners, and simultaneous contacts in diagnostics. For a 1920 × 1080 display at (0, 1080), the center should map to (960, 1620). Enable touch and verify single clicks, double-clicks, dragging, right-clicks, and two-axis scrolling. Check the mouse, keyboard, and trackpad separately. Repeat after changing rotation or scaling, reconnecting USB, and waking the Mac.

For temporary tracing, quit the app first and run the commands below. Keep the output private. It records touch coordinates, reports, and requested actions for up to 15 minutes. Normal launches do not write this trace.

```sh
mkdir -p .build
umask 077
open --stdout "$PWD/.build/session.log" "$HOME/Applications/Mac Touch Monitor.app" --args --trace
```

## Related projects

[MacTouch](https://github.com/kashmeister/mactouch), [Touch-Up](https://github.com/shueber/Touch-Up), and [TouchMyMac](https://github.com/jinghuichen/touchMyMac) are MIT-licensed projects that explore touchscreen input on macOS. Mac Touch Monitor implements its own parser and gesture handling without third-party runtime dependencies.

## Contributing and license

Read [AGENTS.md](AGENTS.md) for contribution and language guidelines. Mac Touch Monitor is available under the [MIT License](LICENSE).
