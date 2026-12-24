package com.pknspace.nimay;

import android.app.*;
import android.bluetooth.*;
import android.content.*;
import android.content.pm.PackageInstaller;
import android.graphics.drawable.Icon;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.view.WindowInsets;
import android.widget.*;
import java.util.List;

public class MainActivity extends Activity {
    private LinearLayout list;
    private String message;
    private Updater.Release update;
    private String updating; // what the update check has to say, if anything
    private final BroadcastReceiver installer = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            int s = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
            if (s == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                startActivity(i.getParcelableExtra(Intent.EXTRA_INTENT, Intent.class));
                updating = null;
            } else if (s == PackageInstaller.STATUS_FAILURE_ABORTED) updating = null; // cancelled
            else if (s != PackageInstaller.STATUS_SUCCESS)
                updating = "Update failed: " + i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
            draw();
        }
    };
    private final BroadcastReceiver changes = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { draw(); }
    };

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        ScrollView scroll = new ScrollView(this);
        scroll.addView(list);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        scroll.setOnApplyWindowInsetsListener((v, in) -> {
            var bars = in.getInsets(WindowInsets.Type.systemBars());
            v.setPadding(pad, bars.top + pad, pad, bars.bottom + pad);
            return in;
        });
        if (getActionBar() != null) getActionBar().hide();
        setContentView(scroll);
        registerReceiver(installer, new IntentFilter(Updater.INSTALLED), RECEIVER_NOT_EXPORTED);
        if (b == null) checkForUpdate(false);
        if (!Core.allowed(this))
            requestPermissions(new String[] {Core.PERMISSIONS[0], Core.PERMISSIONS[1], "android.permission.POST_NOTIFICATIONS"}, 1);
    }

    @Override protected void onStart() {
        super.onStart();
        IntentFilter f = new IntentFilter(BluetoothDevice.ACTION_ACL_CONNECTED);
        f.addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED);
        registerReceiver(changes, f, RECEIVER_EXPORTED);
        HolderService.sync(this);
        draw();
    }
    @Override protected void onDestroy() { super.onDestroy(); unregisterReceiver(installer); }
    @Override protected void onStop() { super.onStop(); unregisterReceiver(changes); }
    @Override public void onRequestPermissionsResult(int r, String[] p, int[] g) { HolderService.sync(this); draw(); }

    private void draw() {
        list.removeAllViews();
        if (!Core.allowed(this)) {
            text("Nimay needs the Nearby devices permission to switch your earbuds.", 16);
            button("Open app settings", () -> startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName()))));
            return;
        }
        boolean here = Core.linked(Core.buds(this));
        text(message != null ? message : here ? "Earbuds are on this phone" : "Earbuds aren't on this phone", 22);
        if (!here) button("Connect here", () -> {
            message = "Connecting…";
            draw();
            Core.pull(getApplicationContext(), error -> { message = error; draw(); });
        });
        button("Add Quick Settings tile", () -> getSystemService(StatusBarManager.class).requestAddTileService(
                new ComponentName(this, BudsTile.class), "Earbuds", Icon.createWithResource(this, R.drawable.buds), getMainExecutor(), r -> { }));
        choices("Earbuds", "buds", Core.bonded(this, BluetoothClass.Device.Major.AUDIO_VIDEO), Core.buds(this));
        text("Version " + Updater.version(this), 14);
        if (updating != null) text(updating, 16);
        if (update != null) button("Update to " + update.tag(), this::install);
        else button("Check for updates", () -> checkForUpdate(true));
    }

    /** Unless `asked`, says nothing except that there is an update. */
    private void checkForUpdate(boolean asked) {
        if (Updater.version(this).equals("dev")) {
            if (asked) { updating = "Updates are off: this is a development build."; draw(); }
            return;
        }
        if (asked) { updating = "Checking…"; draw(); }
        Core.WORK.execute(() -> {
            Updater.Release found = null;
            String say = asked ? "You're up to date." : null;
            try {
                found = Updater.check(this);
                if (found != null) say = "An update is available.";
            } catch (Exception e) { say = asked ? "Couldn't check: " + e.getMessage() : null; }
            Updater.Release f = found;
            String s = say;
            runOnUiThread(() -> { update = f; updating = s; draw(); });
        });
    }

    private void install() {
        if (!getPackageManager().canRequestPackageInstalls()) {
            updating = "Allow Nimay to install apps, then come back and tap Update again.";
            draw();
            startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + getPackageName())));
            return;
        }
        updating = "Downloading…";
        draw();
        Updater.Release r = update;
        Core.WORK.execute(() -> {
            try { Updater.install(getApplicationContext(), r); }
            catch (Exception e) { runOnUiThread(() -> { updating = "Update failed: " + e.getMessage(); draw(); }); }
        });
    }

    private void choices(String title, String key, List<BluetoothDevice> devices, BluetoothDevice current) {
        text(title, 14);
        if (devices.isEmpty()) text("None paired. Pair it in Bluetooth settings first.", 16);
        RadioGroup g = new RadioGroup(this);
        for (BluetoothDevice d : devices) {
            RadioButton r = new RadioButton(this);
            r.setText(d.getAlias());
            r.setId(android.view.View.generateViewId());
            g.addView(r);
            r.setChecked(d.equals(current));
            r.setOnClickListener(v -> {
                Core.prefs(this).edit().putString(key, d.getAddress()).apply();
                HolderService.sync(this);
                message = null;
                draw();
            });
        }
        list.addView(g);
    }
    private void text(String s, int sp) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(sp);
        t.setPadding(0, 32, 0, 16);
        list.addView(t);
    }
    private void button(String s, Runnable r) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setOnClickListener(v -> r.run());
        list.addView(b);
    }
}
