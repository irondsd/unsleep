package dev.irondsd.unsleep.android;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.content.res.ColorStateList;
import android.graphics.Insets;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;

import java.text.DateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.UUID;

public final class MainActivity extends Activity {
    private static final int NEARBY_REQUEST = 1;

    private SharedPreferences settings;
    private PairingSession pairing;
    private boolean pairAfterPermission;
    private boolean refreshingInterval;
    private String pairingMessage;
    private TextView headline;
    private TextView detail;
    private TextView lastEvent;
    private TextView intervalHint;
    private Spinner interval;
    private LinearLayout intervalPanel;
    private Button primary;
    private Button forget;
    private final SharedPreferences.OnSharedPreferenceChangeListener listener = (prefs, key) -> render();

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        settings = BeaconSettings.preferences(this);

        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setBackgroundColor(getColor(R.color.canvas));
        scroll.setOnApplyWindowInsetsListener((view, insets) -> {
            Insets safe = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            view.setPadding(safe.left, safe.top, safe.right, safe.bottom);
            return insets;
        });
        LinearLayout body = column();
        body.setPadding(dp(24), dp(26), dp(24), dp(32));
        scroll.addView(body);
        setContentView(scroll);

        LinearLayout brand = new LinearLayout(this);
        brand.setGravity(Gravity.CENTER_VERTICAL);
        ImageView mark = new ImageView(this);
        mark.setImageResource(R.drawable.ic_unsleep);
        mark.setImageTintList(ColorStateList.valueOf(getColor(R.color.accent_ink)));
        mark.setBackground(shape(R.color.accent, 13));
        mark.setPadding(dp(9), dp(9), dp(9), dp(9));
        mark.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        brand.addView(mark, new LinearLayout.LayoutParams(dp(40), dp(40)));
        TextView name = text("Unsleep", 21, true, R.color.ink);
        LinearLayout.LayoutParams nameSize = new LinearLayout.LayoutParams(-2, -2);
        nameSize.setMarginStart(dp(12));
        brand.addView(name, nameSize);
        add(body, brand, 0);

        LinearLayout statusPanel = panel();
        headline = text("", 29, true, R.color.ink);
        headline.setAccessibilityHeading(true);
        headline.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        add(statusPanel, headline, 0);
        detail = text("", 16, false, R.color.subtle);
        add(statusPanel, detail, 10);
        lastEvent = text("", 14, false, R.color.subtle);
        add(statusPanel, lastEvent, 10);
        primary = new Button(this);
        styleButton(primary, true);
        primary.setOnClickListener(view -> handlePrimary());
        add(statusPanel, primary, 20);
        add(body, statusPanel, 26);

        intervalPanel = panel();
        TextView intervalLabel = text("Broadcast interval", 17, true, R.color.ink);
        intervalLabel.setLabelFor(R.id.interval);
        add(intervalPanel, intervalLabel, 0);
        interval = new Spinner(this);
        interval.setId(R.id.interval);
        interval.setMinimumHeight(dp(48));
        ArrayAdapter<String> options = new ArrayAdapter<>(this, android.R.layout.simple_spinner_item,
            BeaconSettings.INTERVAL_LABELS);
        options.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        interval.setAdapter(options);
        interval.setSelection(BeaconSettings.intervalIndex(settings.getInt(BeaconSettings.INTERVAL,
            BeaconSettings.DEFAULT_INTERVAL)));
        add(intervalPanel, interval, 5);
        intervalHint = text("", 14, false, R.color.subtle);
        add(intervalPanel, intervalHint, 4);
        interval.setOnItemSelectedListener(new android.widget.AdapterView.OnItemSelectedListener() {
            @Override public void onItemSelected(android.widget.AdapterView<?> parent, View view, int position, long id) {
                int seconds = BeaconSettings.INTERVALS[position];
                updateIntervalHint(seconds);
                if (refreshingInterval || seconds == savedInterval()
                        || !settings.getBoolean(BeaconSettings.PAIRED, false)) return;
                settings.edit().putInt(BeaconSettings.INTERVAL, seconds).apply();
                if (BeaconService.running) startBroadcast();
            }
            @Override public void onNothingSelected(android.widget.AdapterView<?> parent) { }
        });
        add(body, intervalPanel, 16);

        forget = new Button(this);
        forget.setText("Forget Mac");
        styleButton(forget, false);
        forget.setOnClickListener(view -> new AlertDialog.Builder(this)
            .setTitle("Forget this Mac?")
            .setMessage("Broadcasting will stop. Pair again to use Unsleep with your Mac.")
            .setNegativeButton("Cancel", null)
            .setPositiveButton("Forget", (dialog, which) -> forgetMac())
            .show());
        add(body, forget, 12);
        render();
        if (settings.getBoolean(BeaconSettings.PAIRED, false)
                && settings.getBoolean(BeaconSettings.ENABLED, false) && !BeaconService.running) {
            startBroadcast();
        }
    }

    @Override protected void onStart() {
        super.onStart();
        settings.registerOnSharedPreferenceChangeListener(listener);
        render();
    }

    @Override protected void onStop() {
        settings.unregisterOnSharedPreferenceChangeListener(listener);
        super.onStop();
    }

    @Override protected void onDestroy() {
        if (pairing != null) pairing.close();
        super.onDestroy();
    }

    private void handlePrimary() {
        if (pairing != null) {
            pairing.close();
            pairing = null;
            pairingMessage = null;
            render();
        } else if (!settings.getBoolean(BeaconSettings.PAIRED, false)) {
            requestBluetooth(true);
        } else if (BeaconService.running) {
            stopBroadcast();
        } else {
            requestBluetooth(false);
        }
    }

    private void requestBluetooth(boolean pair) {
        ArrayList<String> permissions = new ArrayList<>();
        for (String permission : new String[]{Manifest.permission.BLUETOOTH_ADVERTISE, Manifest.permission.BLUETOOTH_CONNECT}) {
            if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) permissions.add(permission);
        }
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED && !settings.getBoolean("notificationRequested", false)) {
            settings.edit().putBoolean("notificationRequested", true).apply();
            permissions.add(Manifest.permission.POST_NOTIFICATIONS);
        }
        pairAfterPermission = pair;
        if (permissions.isEmpty()) continueWithBluetooth();
        else requestPermissions(permissions.toArray(new String[0]), NEARBY_REQUEST);
    }

    @Override public void onRequestPermissionsResult(int request, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(request, permissions, results);
        if (request == NEARBY_REQUEST) continueWithBluetooth();
    }

    private void continueWithBluetooth() {
        if (checkSelfPermission(Manifest.permission.BLUETOOTH_ADVERTISE) != PackageManager.PERMISSION_GRANTED
                || checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
            pairingMessage = "Allow Nearby devices in Android Settings, then try again.";
            render();
            return;
        }
        pairingMessage = null;
        if (pairAfterPermission) startPairing();
        else startBroadcast();
    }

    private void startPairing() {
        pairingMessage = "Starting Bluetooth discovery…";
        pairing = new PairingSession(this, UUID.randomUUID(), new PairingSession.Listener() {
            @Override public void ready() {
                pairingMessage = "On your Mac, open Unsleep Settings, select this phone, and click Pair. Confirm any Bluetooth prompts.";
                render();
            }
            @Override public void failed(String message) {
                pairing = null;
                pairingMessage = message;
                render();
            }
            @Override public void paired(UUID phoneId) {
                pairing = null;
                pairingMessage = null;
                startBroadcast();
            }
        });
        render();
        pairing.start();
    }

    private void startBroadcast() {
        settings.edit().putBoolean(BeaconSettings.ENABLED, true).apply();
        try {
            startForegroundService(new Intent(this, BeaconService.class));
        } catch (IllegalStateException | SecurityException ex) {
            pairingMessage = "Open Unsleep and tap Start broadcasting to resume.";
            render();
        }
    }

    private void stopBroadcast() {
        settings.edit().putBoolean(BeaconSettings.ENABLED, false).apply();
        stopService(new Intent(this, BeaconService.class));
    }

    private void forgetMac() {
        stopBroadcast();
        settings.edit().remove(BeaconSettings.PHONE_ID).remove(BeaconSettings.PAIRED).apply();
        pairingMessage = null;
        render();
    }

    private int savedInterval() {
        return settings.getInt(BeaconSettings.INTERVAL, BeaconSettings.DEFAULT_INTERVAL);
    }

    private void updateIntervalHint(int seconds) {
        intervalHint.setText(BeaconSettings.usesExtendedAdvertising(seconds)
            ? "Experimental. Extended Bluetooth advertisements may be missed by some Macs."
            : "Your change applies to the paired Mac automatically.");
    }

    private void render() {
        boolean paired = settings.getBoolean(BeaconSettings.PAIRED, false);
        boolean pairingNow = pairing != null;
        boolean serviceRunning = BeaconService.running;
        String event = settings.getString(BeaconSettings.LAST_EVENT, "");
        long eventTime = settings.getLong(BeaconSettings.EVENT_TIME, 0);

        intervalPanel.setVisibility(paired && !pairingNow ? View.VISIBLE : View.GONE);
        forget.setVisibility(paired && !pairingNow ? View.VISIBLE : View.GONE);
        lastEvent.setVisibility(paired && !pairingNow && eventTime > 0 ? View.VISIBLE : View.GONE);
        if (pairingNow) {
            headline.setText("Pairing mode");
            detail.setText(pairingMessage);
            primary.setText("Cancel pairing");
        } else if (!paired) {
            headline.setText("Pair your phone");
            detail.setText(pairingMessage == null
                ? "Pair once with Unsleep on your Mac. Your phone can then keep it awake when you’re nearby."
                : pairingMessage);
            primary.setText("Pair with Mac");
        } else {
            headline.setText("Paired with your Mac");
            detail.setText(pairingMessage != null ? pairingMessage
                : (serviceRunning ? event : "Broadcasting is off."));
            lastEvent.setText((serviceRunning ? "Last updated " : event + " · ")
                + DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT).format(new Date(eventTime)));
            primary.setText(serviceRunning ? "Stop broadcasting" : "Start broadcasting");
            int seconds = savedInterval();
            if (interval.getSelectedItemPosition() != BeaconSettings.intervalIndex(seconds)) {
                refreshingInterval = true;
                interval.setSelection(BeaconSettings.intervalIndex(seconds));
                refreshingInterval = false;
            }
            updateIntervalHint(seconds);
        }
    }

    private LinearLayout panel() {
        LinearLayout panel = column();
        panel.setPadding(dp(20), dp(20), dp(20), dp(20));
        GradientDrawable background = shape(R.color.surface, 22);
        background.setStroke(dp(1), getColor(R.color.border));
        panel.setBackground(background);
        return panel;
    }

    private LinearLayout column() {
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        return layout;
    }

    private TextView text(String value, int size, boolean strong, int color) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(getColor(color));
        if (strong) view.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        return view;
    }

    private void styleButton(Button button, boolean filled) {
        button.setAllCaps(false);
        button.setMinHeight(dp(50));
        button.setTextColor(getColor(filled ? R.color.accent_ink : R.color.ink));
        GradientDrawable background = shape(filled ? R.color.accent : R.color.canvas, 14);
        if (!filled) background.setStroke(dp(1), getColor(R.color.border));
        button.setBackground(new RippleDrawable(ColorStateList.valueOf(getColor(R.color.ripple)), background, null));
    }

    private GradientDrawable shape(int color, int radius) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setColor(getColor(color));
        drawable.setCornerRadius(dp(radius));
        return drawable;
    }

    private void add(LinearLayout container, View view, int top) {
        LinearLayout.LayoutParams size = new LinearLayout.LayoutParams(-1, -2);
        size.topMargin = dp(top);
        container.addView(view, size);
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
