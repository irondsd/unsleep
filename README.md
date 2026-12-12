# Unsleep

Unsleep is a macOS menu-bar app for keeping your Mac or displays awake while your phone is nearby. It requires macOS 13 or later.

## Build and open

With the Xcode Command Line Tools installed, run this from the project directory:

```sh
./build.sh
open build/Unsleep.app
```

Quit Unsleep from its menu before rebuilding a running copy.

## Set up the phone

1. Open Unsleep on Android and tap **Pair with Mac**.
2. Open the crescent in the Mac menu bar, choose **Settings…**, select your phone, and click **Pair**. Confirm any Bluetooth prompts. The phone starts broadcasting automatically.
3. Enable **Keep Mac Awake**, **Keep Displays On**, or both.

The menu shows **Phone nearby** and adds a dot to the crescent when it receives a matching advertisement. After five minutes without one, the app releases its idle-sleep assertions. The menu also shows when Bluetooth is off or access is denied. A first pairing enables **Keep Mac Awake** if neither option has been set. Unsleep saves both options across launches.

**Keep Mac Awake** lets the displays turn off on their normal timer. **Keep Displays On** also prevents idle system sleep while active, as part of macOS’s display-sleep behavior. To see the active assertions, run `pmset -g assertions` in Terminal and look for `Unsleep`.

## Quiet Hours

In **Settings…**, enable **Quiet Hours** and set the start and end times in your Mac’s local time. An overnight range can start at 11:00 PM and end at 7:00 AM. When the range starts, Unsleep stops scanning and releases both sleep assertions. It resumes scanning at the end of the range if either sleep control is enabled.

## Android companion

See the [Android setup and build instructions](android/README.md).
