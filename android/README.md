# Unsleep for Android

Unsleep broadcasts your phone’s presence to the Unsleep macOS menu-bar app. It requires Android 12 or later and support for Bluetooth LE advertising.

## Pair a Mac

1. Open Unsleep on Android and tap **Pair with Mac**. Allow **Nearby devices**.
2. Open Unsleep **Settings…** on the Mac, select the phone, and click **Pair**. Confirm any Bluetooth pairing prompts on both devices.
3. The phone starts broadcasting after pairing. When the Mac detects it, the menu shows **Phone nearby** and the crescent gets a dot. The Mac’s keep-awake controls follow that same status.

Pairing uses an encrypted Bluetooth connection to exchange the phone’s randomly generated presence ID. After pairing, the regular broadcasts are connectionless. If you were using nRF Connect, you can turn off its advertiser.

## Broadcast interval

The default is **5 seconds**. The **1**, **2**, **5**, and **10 second** options use legacy Bluetooth LE. The **30** and **60 second** options are experimental and require Bluetooth LE Extended Advertising support. Some Macs may miss those broadcasts even when Android reports that it started them.

Interval changes apply immediately while broadcasting. On the Mac, the phone stays **nearby** for five minutes after its last received packet. Quiet Hours pause phone detection and release Unsleep’s sleep assertions.

The Android app uses a foreground service with no advertising timeout. Android can still stop an app. Reopening Unsleep resumes broadcasting if it was previously enabled.

## Build

Use JDK 17 and install Android SDK Platform 37. Set `ANDROID_HOME` to the SDK directory, then run these commands from `android/`.

```sh
./gradlew :app:assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```
