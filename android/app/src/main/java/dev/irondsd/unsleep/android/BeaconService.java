package dev.irondsd.unsleep.android;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothManager;
import android.bluetooth.le.AdvertiseData;
import android.bluetooth.le.AdvertisingSet;
import android.bluetooth.le.AdvertisingSetCallback;
import android.bluetooth.le.AdvertisingSetParameters;
import android.bluetooth.le.BluetoothLeAdvertiser;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.ServiceInfo;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.ParcelUuid;

public final class BeaconService extends Service {
    static final String STOP = "dev.irondsd.unsleep.android.STOP";
    private static final String CHANNEL = "broadcast";
    private static final int NOTIFICATION_ID = 1;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable retry = this::startBroadcast;
    private BluetoothLeAdvertiser advertiser;
    private AdvertisingSetCallback callback;
    private SharedPreferences settings;
    private boolean foreground;
    private int retries;
    static boolean running;

    private final BroadcastReceiver bluetoothChanges = new BroadcastReceiver() {
        @Override public void onReceive(Context context, Intent intent) {
            int state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR);
            if (state == BluetoothAdapter.STATE_OFF || state == BluetoothAdapter.STATE_ON) {
                retries = 0;
                if (settings.getBoolean(BeaconSettings.ENABLED, false)) startBroadcast();
            }
        }
    };

    @Override public void onCreate() {
        super.onCreate();
        settings = BeaconSettings.preferences(this);
        NotificationManager notifications = getSystemService(NotificationManager.class);
        notifications.createNotificationChannel(new NotificationChannel(
            CHANNEL, "Unsleep broadcasting", NotificationManager.IMPORTANCE_LOW
        ));
        IntentFilter filter = new IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(bluetoothChanges, filter, Context.RECEIVER_EXPORTED);
        } else {
            registerReceiver(bluetoothChanges, filter);
        }
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && STOP.equals(intent.getAction())) {
            settings.edit().putBoolean(BeaconSettings.ENABLED, false).apply();
        }
        if (!settings.getBoolean(BeaconSettings.ENABLED, false)) {
            stopSelf();
            return START_NOT_STICKY;
        }

        try {
            startForeground(NOTIFICATION_ID, notification("Starting Bluetooth…"),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE);
        } catch (SecurityException ex) {
            record("Allow Nearby devices to broadcast.");
            stopSelf();
            return START_NOT_STICKY;
        }
        foreground = true;
        running = true;
        retries = 0;
        startBroadcast();
        return START_STICKY;
    }

    private void startBroadcast() {
        stopBroadcast();
        try {
            BluetoothAdapter adapter = getSystemService(BluetoothManager.class).getAdapter();
            if (adapter == null || !adapter.isEnabled()) {
                record("Bluetooth is off. Waiting for it to turn on.");
                return;
            }
            advertiser = adapter.getBluetoothLeAdvertiser();
            if (advertiser == null) {
                record("This phone doesn't support Bluetooth LE advertising.");
                return;
            }

            int selected = settings.getInt(BeaconSettings.INTERVAL, BeaconSettings.DEFAULT_INTERVAL);
            int seconds = BeaconSettings.INTERVALS[BeaconSettings.intervalIndex(selected)];
            boolean extended = BeaconSettings.usesExtendedAdvertising(seconds);
            if (extended && !adapter.isLeExtendedAdvertisingSupported()) {
                record("This phone needs an interval of 10 seconds or less.");
                return;
            }
            String id = settings.getString(BeaconSettings.PHONE_ID, "");
            AdvertiseData data = new AdvertiseData.Builder()
                .addServiceSolicitationUuid(new ParcelUuid(BeaconSettings.parsePhoneId(id)))
                .build();
            AdvertisingSetParameters parameters = new AdvertisingSetParameters.Builder()
                .setLegacyMode(!extended)
                .setConnectable(false)
                .setScannable(false)
                .setInterval(BeaconSettings.intervalUnits(seconds))
                .setTxPowerLevel(-7)
                .build();

            callback = new AdvertisingSetCallback() {
                @Override public void onAdvertisingSetStarted(AdvertisingSet set, int txPower, int status) {
                    if (callback != this) return;
                    if (status == ADVERTISE_SUCCESS) {
                        retries = 0;
                        record("Broadcasting every " + seconds + (seconds == 1 ? " second" : " seconds"));
                    } else {
                        handleFailure(status);
                    }
                }

                @Override public void onAdvertisingEnabled(AdvertisingSet set, boolean enabled, int status) {
                    if (callback == this && (!enabled || status != ADVERTISE_SUCCESS)) {
                        record("Broadcast interrupted. Retrying…");
                        scheduleRetry();
                    }
                }
            };
            record("Starting Bluetooth broadcast…");
            advertiser.startAdvertisingSet(parameters, data, null, null, null, 0, 0, callback, handler);
        } catch (SecurityException ex) {
            record("Allow Nearby devices to broadcast.");
        } catch (IllegalArgumentException ex) {
            record("Could not start this broadcast. Check the Phone ID and interval.");
        }
    }

    private void handleFailure(int status) {
        if (status == AdvertisingSetCallback.ADVERTISE_FAILED_INTERNAL_ERROR
                || status == AdvertisingSetCallback.ADVERTISE_FAILED_TOO_MANY_ADVERTISERS) {
            record("Bluetooth could not start (error " + status + "). Retrying…");
            scheduleRetry();
        } else {
            record("Bluetooth rejected the broadcast (error " + status + "). Try a shorter interval.");
        }
    }

    private void scheduleRetry() {
        handler.removeCallbacks(retry);
        long delay = Math.min(60_000L, 5_000L << Math.min(retries, 4));
        retries = Math.min(retries + 1, 4);
        handler.postDelayed(retry, delay);
    }

    private void stopBroadcast() {
        handler.removeCallbacks(retry);
        AdvertisingSetCallback previous = callback;
        callback = null;
        if (advertiser != null && previous != null) {
            try {
                advertiser.stopAdvertisingSet(previous);
            } catch (SecurityException ignored) {
                // Android can revoke Bluetooth permissions while the service is running.
            }
        }
        advertiser = null;
    }

    private void record(String message) {
        settings.edit().putString(BeaconSettings.LAST_EVENT, message)
            .putLong(BeaconSettings.EVENT_TIME, System.currentTimeMillis()).apply();
        if (foreground) getSystemService(NotificationManager.class).notify(NOTIFICATION_ID, notification(message));
    }

    private Notification notification(String text) {
        int flags = PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT;
        PendingIntent open = PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class), flags);
        PendingIntent stop = PendingIntent.getService(this, 1, new Intent(this, BeaconService.class).setAction(STOP), flags);
        return new Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_unsleep)
            .setContentTitle("Unsleep")
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(new Notification.Action.Builder(null, "Stop", stop).build())
            .build();
    }

    @Override public void onDestroy() {
        running = false;
        foreground = false;
        stopBroadcast();
        unregisterReceiver(bluetoothChanges);
        if (!settings.getBoolean(BeaconSettings.ENABLED, false)) record("Broadcast stopped.");
        stopForeground(STOP_FOREGROUND_REMOVE);
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
