package dev.irondsd.unsleep.android;

import android.content.Context;
import android.content.SharedPreferences;

import java.util.UUID;

final class BeaconSettings {
    static final String PHONE_ID = "phoneId";
    static final String INTERVAL = "interval";
    static final String ENABLED = "enabled";
    static final String PAIRED = "paired";
    static final String LAST_EVENT = "lastEvent";
    static final String EVENT_TIME = "eventTime";

    static final int DEFAULT_INTERVAL = 5;
    static final int[] INTERVALS = {1, 2, 5, 10, 30, 60};
    static final String[] INTERVAL_LABELS = {
        "1 second", "2 seconds", "5 seconds", "10 seconds",
        "30 seconds (experimental)", "60 seconds (experimental)"
    };

    static SharedPreferences preferences(Context context) {
        return context.getSharedPreferences("beacon", Context.MODE_PRIVATE);
    }

    static UUID parsePhoneId(String text) {
        if (!text.matches("[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}")) {
            throw new IllegalArgumentException("Enter a 128-bit UUID.");
        }
        return UUID.fromString(text);
    }

    static int intervalIndex(int seconds) {
        for (int index = 0; index < INTERVALS.length; index++) {
            if (INTERVALS[index] == seconds) return index;
        }
        return 2;
    }

    static boolean usesExtendedAdvertising(int seconds) {
        return seconds > 10;
    }

    static int intervalUnits(int seconds) {
        return seconds * 1600;
    }
}
