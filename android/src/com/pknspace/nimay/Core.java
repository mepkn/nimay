package com.pknspace.nimay;

import android.bluetooth.*;
import android.bluetooth.le.*;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import java.io.IOException;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Consumer;

/** Everything that touches Bluetooth. Blocking methods run on worker threads only. */
final class Core {
    static final String TAG = "Nimay";
    static final Handler MAIN = new Handler(Looper.getMainLooper());
    static final ScheduledExecutorService WORK = Executors.newScheduledThreadPool(3);
    private static final AtomicBoolean pulling = new AtomicBoolean();

    /** One "Nearby devices" prompt covers both. */
    static final String[] PERMISSIONS = {
        "android.permission.BLUETOOTH_CONNECT", "android.permission.BLUETOOTH_ADVERTISE"};

    static boolean allowed(Context c) {
        for (String p : PERMISSIONS) if (c.checkSelfPermission(p) != 0) return false;
        return true;
    }

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("nimay", 0); }

    static BluetoothAdapter adapter(Context c) { return c.getSystemService(BluetoothManager.class).getAdapter(); }

    static List<BluetoothDevice> bonded(Context c, int major) {
        List<BluetoothDevice> l = new ArrayList<>();
        BluetoothAdapter a = adapter(c);
        if (a == null || !allowed(c)) return l;
        for (BluetoothDevice d : a.getBondedDevices())
            if (d.getBluetoothClass() != null && d.getBluetoothClass().getMajorDeviceClass() == major) l.add(d);
        return l;
    }

    private static BluetoothDevice chosen(Context c, String key, int major) {
        List<BluetoothDevice> l = bonded(c, major);
        String saved = prefs(c).getString(key, null);
        for (BluetoothDevice d : l) if (d.getAddress().equals(saved)) return d;
        return l.size() == 1 ? l.get(0) : null;
    }
    static BluetoothDevice buds(Context c) { return chosen(c, "buds", BluetoothClass.Device.Major.AUDIO_VIDEO); }

    static boolean linked(BluetoothDevice d) {
        try { return d != null && (boolean) BluetoothDevice.class.getMethod("isConnected").invoke(d); }
        catch (ReflectiveOperationException e) { Log.w(TAG, e); return false; }
    }

    /** Hidden but not blocked: needs only BLUETOOTH_CONNECT (HFP connect needs more, so Android brings that up). */
    private static boolean call(BluetoothProfile p, String method, BluetoothDevice d) {
        try { return (boolean) p.getClass().getMethod(method, BluetoothDevice.class).invoke(p, d); }
        catch (ReflectiveOperationException e) { Log.w(TAG, method, e); return false; }
    }

    private static final Map<Integer, BluetoothProfile> proxies = new ConcurrentHashMap<>();

    private static BluetoothProfile proxy(Context c, int profile) throws IOException {
        BluetoothProfile have = proxies.get(profile);
        if (have != null) return have;
        CompletableFuture<BluetoothProfile> f = new CompletableFuture<>();
        adapter(c).getProfileProxy(c.getApplicationContext(), new BluetoothProfile.ServiceListener() {
            @Override public void onServiceConnected(int p, BluetoothProfile x) { proxies.put(p, x); f.complete(x); }
            @Override public void onServiceDisconnected(int p) { proxies.remove(p); }
        }, profile);
        try { return f.get(3, TimeUnit.SECONDS); }
        catch (Exception e) { throw new IOException("Bluetooth isn't ready", e); }
    }

    /** Take the buds. `done` runs on the main thread with null, or what went wrong. */
    static void pull(Context c, Consumer<String> done) {
        if (!pulling.compareAndSet(false, true)) return;
        WORK.execute(() -> {
            String error;
            try { error = pullNow(c); }
            catch (Exception e) { Log.w(TAG, e); error = e.getMessage(); }
            finally { pulling.set(false); }
            String result = error;
            Log.i(TAG, "pull: " + (result == null ? "connected" : result));
            MAIN.post(() -> done.accept(result));
        });
    }

    private static String pullNow(Context c) throws Exception {
        if (!allowed(c)) return "Open Nimay and allow Nearby devices";
        if (!adapter(c).isEnabled()) return "Turn Bluetooth on first";
        BluetoothDevice buds = buds(c);
        if (buds == null) return "Open Nimay and choose your earbuds";
        BluetoothProfile a2dp = proxy(c, BluetoothProfile.A2DP);
        if (a2dp.getConnectionState(buds) == BluetoothProfile.STATE_CONNECTED) return null;

        BluetoothLeAdvertiser ads = adapter(c).getBluetoothLeAdvertiser();
        AdvertiseCallback asking = ads == null ? null
                : Link.advertise(ads, Link.wanted(buds), false, AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY);
        try {
            // The Mac needs about a second. Paging the buds while it still has them only wastes time.
            Thread.sleep(1200);
            long end = System.currentTimeMillis() + 15_000;
            while (System.currentTimeMillis() < end) {
                int s = a2dp.getConnectionState(buds);
                if (s == BluetoothProfile.STATE_CONNECTED) return null;
                if (s == BluetoothProfile.STATE_DISCONNECTED) { call(a2dp, "connect", buds); Thread.sleep(300); }
                Thread.sleep(150);
            }
            return "Couldn't reach the earbuds";
        } finally { if (asking != null) ads.stopAdvertising(asking); }
    }

    /** Drop both profiles; only when the link itself is gone will the buds accept the Mac. */
    static boolean release(Context c, BluetoothDevice buds) throws Exception {
        call(proxy(c, BluetoothProfile.HEADSET), "disconnect", buds);
        call(proxy(c, BluetoothProfile.A2DP), "disconnect", buds);
        for (int i = 0; i < 50 && linked(buds); i++) Thread.sleep(100);
        return !linked(buds);
    }
}
