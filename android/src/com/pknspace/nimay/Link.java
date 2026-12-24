package com.pknspace.nimay;

import android.bluetooth.BluetoothDevice;
import android.bluetooth.le.*;
import android.os.ParcelUuid;
import android.util.Log;
import java.util.UUID;

/** What both sides agree on; Link.swift describes the protocol. */
final class Link {
    static final UUID PHONE = UUID.fromString("7b1f4c52-3d0e-4a86-9c55-6b61616e0002");
    static final UUID RELEASE = UUID.fromString("7b1f4c52-3d0e-4a86-9c55-6b61616e0003");

    static UUID wanted(BluetoothDevice buds) {
        return UUID.fromString("7b1f4c52-3d0e-4a86-9c56-" + buds.getAddress().replace(":", ""));
    }

    static byte[] address(BluetoothDevice d) {
        String[] p = d.getAddress().split(":");
        byte[] b = new byte[6];
        for (int i = 0; i < 6; i++) b[i] = (byte) Integer.parseInt(p[i], 16);
        return b;
    }

    /** Broadcasts a service UUID until the callback is passed to stopAdvertising. */
    static AdvertiseCallback advertise(BluetoothLeAdvertiser a, UUID service, boolean connectable, int mode) {
        AdvertiseCallback cb = new AdvertiseCallback() {
            @Override public void onStartFailure(int e) { Log.w(Core.TAG, "advertising failed " + e); }
        };
        a.startAdvertising(new AdvertiseSettings.Builder().setConnectable(connectable).setTimeout(0).setAdvertiseMode(mode).build(),
                new AdvertiseData.Builder().addServiceUuid(new ParcelUuid(service)).build(), cb);
        return cb;
    }
}
