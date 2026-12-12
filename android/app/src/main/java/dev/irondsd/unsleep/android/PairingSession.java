package dev.irondsd.unsleep.android;

import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothGatt;
import android.bluetooth.BluetoothGattCharacteristic;
import android.bluetooth.BluetoothGattServer;
import android.bluetooth.BluetoothGattServerCallback;
import android.bluetooth.BluetoothGattService;
import android.bluetooth.BluetoothManager;
import android.bluetooth.le.AdvertiseCallback;
import android.bluetooth.le.AdvertiseData;
import android.bluetooth.le.AdvertiseSettings;
import android.bluetooth.le.BluetoothLeAdvertiser;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelUuid;

import java.nio.ByteBuffer;
import java.util.Arrays;
import java.util.UUID;

final class PairingSession implements AutoCloseable {
    // The same protocol identifiers are defined in Sources/PhonePairing.swift.
    private static final UUID SERVICE = UUID.fromString("4B247242-EA34-4028-AE73-3B6B10C27ABB");
    private static final UUID EXCHANGE = UUID.fromString("46EC7C13-66D3-49A9-ACBD-02DE3214D60C");
    private static final long WINDOW_MS = 120_000;

    interface Listener {
        void ready();
        void failed(String message);
        void paired(UUID phoneId);
    }

    private final Context context;
    private final Listener listener;
    private final UUID phoneId;
    private final byte[] payload;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private BluetoothGattServer server;
    private BluetoothLeAdvertiser advertiser;
    private AdvertiseCallback advertisement;
    private BluetoothDevice reader;
    private boolean complete;
    private final Runnable timeout = () -> fail("Pairing expired. Tap Pair with Mac to try again.");

    PairingSession(Context context, UUID phoneId, Listener listener) {
        this.context = context;
        this.listener = listener;
        this.phoneId = phoneId;
        payload = ByteBuffer.allocate(16).putLong(phoneId.getMostSignificantBits())
            .putLong(phoneId.getLeastSignificantBits()).array();
    }

    void start() {
        try {
            BluetoothManager manager = context.getSystemService(BluetoothManager.class);
            BluetoothAdapter adapter = manager.getAdapter();
            if (adapter == null || !adapter.isEnabled()) {
                fail("Turn on Bluetooth to find your Mac.");
                return;
            }
            advertiser = adapter.getBluetoothLeAdvertiser();
            server = manager.openGattServer(context, callbacks);
            if (advertiser == null || server == null) {
                fail("Bluetooth pairing is unavailable on this phone.");
                return;
            }
            BluetoothGattService service = new BluetoothGattService(SERVICE, BluetoothGattService.SERVICE_TYPE_PRIMARY);
            service.addCharacteristic(new BluetoothGattCharacteristic(EXCHANGE,
                BluetoothGattCharacteristic.PROPERTY_READ | BluetoothGattCharacteristic.PROPERTY_WRITE,
                BluetoothGattCharacteristic.PERMISSION_READ_ENCRYPTED_MITM
                    | BluetoothGattCharacteristic.PERMISSION_WRITE_ENCRYPTED_MITM));
            if (!server.addService(service)) {
                fail("Couldn’t start Bluetooth pairing. Try again.");
                return;
            }
            handler.postDelayed(timeout, WINDOW_MS);
        } catch (SecurityException ex) {
            fail("Allow Nearby devices to pair with your Mac.");
        }
    }

    private void advertise(boolean includeName) {
        if (server == null || advertiser == null) return;
        AdvertiseData data = new AdvertiseData.Builder().addServiceUuid(new ParcelUuid(SERVICE)).build();
        AdvertiseData response = includeName ? new AdvertiseData.Builder().setIncludeDeviceName(true).build() : null;
        AdvertiseSettings options = new AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_BALANCED)
            .setConnectable(true).build();
        advertisement = new AdvertiseCallback() {
            @Override public void onStartSuccess(AdvertiseSettings settings) {
                if (advertisement == this) listener.ready();
            }

            @Override public void onStartFailure(int error) {
                if (advertisement != this) return;
                if (includeName && error == ADVERTISE_FAILED_DATA_TOO_LARGE) advertise(false);
                else fail("Couldn’t make this phone discoverable (Bluetooth error " + error + ").");
            }
        };
        try {
            advertiser.startAdvertising(options, data, response, advertisement);
        } catch (SecurityException ex) {
            fail("Allow Nearby devices to pair with your Mac.");
        } catch (IllegalArgumentException ex) {
            if (includeName) advertise(false);
            else fail("Couldn’t start Bluetooth discovery.");
        }
    }

    private boolean respond(BluetoothDevice device, int request, int status, int offset, byte[] value) {
        try {
            return server != null && server.sendResponse(device, request, status, offset, value);
        } catch (SecurityException ex) {
            fail("Bluetooth access was lost. Allow Nearby devices to pair with your Mac.");
            return false;
        }
    }

    private final BluetoothGattServerCallback callbacks = new BluetoothGattServerCallback() {
        @Override public void onServiceAdded(int status, BluetoothGattService service) {
            handler.post(() -> {
                if (server == null || !SERVICE.equals(service.getUuid())) return;
                if (status == BluetoothGatt.GATT_SUCCESS) advertise(true);
                else fail("Couldn’t start the pairing service (Bluetooth error " + status + ").");
            });
        }

        @Override public void onCharacteristicReadRequest(BluetoothDevice device, int request, int offset,
                BluetoothGattCharacteristic characteristic) {
            handler.post(() -> {
                if (server == null) return;
                if (complete || !EXCHANGE.equals(characteristic.getUuid()) || (reader != null && !reader.equals(device))) {
                    respond(device, request, BluetoothGatt.GATT_READ_NOT_PERMITTED, offset, null);
                    return;
                }
                if (offset < 0 || offset >= payload.length) {
                    respond(device, request, BluetoothGatt.GATT_INVALID_OFFSET, offset, null);
                    return;
                }
                reader = device;
                respond(device, request, BluetoothGatt.GATT_SUCCESS, offset,
                    Arrays.copyOfRange(payload, offset, payload.length));
            });
        }

        @Override public void onCharacteristicWriteRequest(BluetoothDevice device, int request,
                BluetoothGattCharacteristic characteristic, boolean prepared, boolean respond, int offset, byte[] value) {
            byte[] received = value.clone();
            handler.post(() -> {
                if (server == null || !respond) return;
                if (complete || prepared || offset != 0 || !device.equals(reader)
                        || !EXCHANGE.equals(characteristic.getUuid()) || !Arrays.equals(payload, received)) {
                    respond(device, request, BluetoothGatt.GATT_WRITE_NOT_PERMITTED, offset, null);
                    return;
                }
                if (!respond(device, request, BluetoothGatt.GATT_SUCCESS, offset, null)) return;
                complete = true;
                handler.removeCallbacks(timeout);
                BeaconSettings.preferences(context).edit().putBoolean(BeaconSettings.PAIRED, true)
                    .putString(BeaconSettings.PHONE_ID, phoneId.toString()).apply();
                // Give the controller time to deliver the ATT response before closing the link.
                handler.postDelayed(() -> {
                    close();
                    listener.paired(phoneId);
                }, 500);
            });
        }

        @Override public void onConnectionStateChange(BluetoothDevice device, int status, int state) {
            if (state == BluetoothGatt.STATE_DISCONNECTED) {
                handler.post(() -> { if (device.equals(reader)) reader = null; });
            }
        }
    };

    private void fail(String message) {
        close();
        listener.failed(message);
    }

    @Override public void close() {
        handler.removeCallbacksAndMessages(null);
        try {
            if (advertiser != null && advertisement != null) advertiser.stopAdvertising(advertisement);
        } catch (SecurityException ignored) { }
        try {
            if (server != null) server.close();
        } catch (SecurityException ignored) { }
        advertisement = null;
        advertiser = null;
        server = null;
        reader = null;
    }
}
