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

1. Start a Bluetooth LE advertisement on your phone, for example using the **Advertiser** tab in nRF Connect for Mobile. Put a 128-bit **Service UUID** in its advertising data and leave **Connectable** off.
2. Open the crescent icon in the Mac menu bar, choose **Settings…**, paste the same Service UUID, and click **Save**.
3. Turn on **Keep Mac Awake**, **Keep Displays On**, or both. Allow Bluetooth access when macOS prompts.

The menu shows **Phone nearby** when it receives a matching advertisement. After 30 seconds without one, the app releases its idle-sleep assertions. The menu also shows when Bluetooth is off or access is denied. Both options start disabled and are saved across launches.

**Keep Mac Awake** lets the displays turn off on their normal timer. **Keep Displays On** also prevents idle system sleep while active, as part of macOS’s display-sleep behavior. To see the active assertions, run `pmset -g assertions` in Terminal and look for `Unsleep`.

## Quiet Hours

In **Settings…**, enable **Quiet Hours** and set the start and end times in your Mac’s local time. An overnight range can start at 11:00 PM and end at 7:00 AM. When the range starts, Unsleep stops scanning and releases both sleep assertions. It resumes scanning at the end of the range if either sleep control is enabled.
