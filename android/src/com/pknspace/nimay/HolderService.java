package com.pknspace.nimay;

import android.app.*;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.IBinder;
import android.util.Log;
import java.util.Arrays;

/** Runs only while the buds are on this phone, so the Mac can find it and ask for them. */
public class HolderService extends Service {
    private BluetoothGattServer server;
    private BluetoothLeAdvertiser advertiser;
    private volatile AdvertiseCallback advertising;

    static void sync(Context c) {
        Intent i = new Intent(c, HolderService.class);
        try {
            if (Core.allowed(c) && Core.linked(Core.buds(c))) c.startForegroundService(i);
            else c.stopService(i);
        } catch (IllegalStateException e) { Log.w(Core.TAG, "can't start listener", e); }
    }

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public void onCreate() {
        NotificationChannel ch = new NotificationChannel("holder", "Earbuds on this phone", NotificationManager.IMPORTANCE_MIN);
        getSystemService(NotificationManager.class).createNotificationChannel(ch);
        startForeground(1, new Notification.Builder(this, "holder").setSmallIcon(R.drawable.buds)
                .setContentTitle("Earbuds are on this phone").setContentText("Your Mac can take them")
                .setContentIntent(PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class), PendingIntent.FLAG_IMMUTABLE))
                .build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE);
        if (Core.allowed(this)) open();
    }

    @Override public int onStartCommand(Intent i, int f, int id) { return START_STICKY; }

    private void open() {
        server = getSystemService(BluetoothManager.class).openGattServer(this, asked);
        advertiser = Core.adapter(this).getBluetoothLeAdvertiser();
        if (server == null || advertiser == null) { Log.w(Core.TAG, "can't advertise"); return; }
        BluetoothGattService s = new BluetoothGattService(Link.PHONE, BluetoothGattService.SERVICE_TYPE_PRIMARY);
        s.addCharacteristic(new BluetoothGattCharacteristic(Link.RELEASE,
                BluetoothGattCharacteristic.PROPERTY_WRITE, BluetoothGattCharacteristic.PERMISSION_WRITE));
        server.addService(s); // advertising starts once it is in place
    }

    @Override public void onDestroy() {
        BluetoothGattServer s = server;
        if (advertiser != null && advertising != null) advertiser.stopAdvertising(advertising);
        // Letting go of the buds stops this service; leave time for the answer to reach the Mac.
        if (s != null) Core.MAIN.postDelayed(s::close, 2000);
    }

    private final BluetoothGattServerCallback asked = new BluetoothGattServerCallback() {
        @Override public void onServiceAdded(int status, BluetoothGattService s) {
            advertising = Link.advertise(advertiser, Link.PHONE, true, AdvertiseSettings.ADVERTISE_MODE_BALANCED);
        }

        @Override public void onCharacteristicWriteRequest(BluetoothDevice mac, int id, BluetoothGattCharacteristic ch,
                boolean prepared, boolean respond, int offset, byte[] value) {
            BluetoothGattServer s = server;
            Core.WORK.execute(() -> {
                boolean ok = false;
                try {
                    BluetoothDevice buds = Core.buds(HolderService.this);
                    ok = buds != null && Arrays.equals(value, Link.address(buds)) && Core.release(HolderService.this, buds);
                } catch (Exception e) { Log.w(Core.TAG, "release", e); }
                Log.i(Core.TAG, "mac asked for the buds: " + (ok ? "released" : "refused"));
                if (respond) s.sendResponse(mac, id, ok ? BluetoothGatt.GATT_SUCCESS : BluetoothGatt.GATT_FAILURE, 0, null);
            });
        }
    };
}
