package com.pknspace.kaan;

import android.bluetooth.BluetoothDevice;
import android.content.*;
import android.service.quicksettings.TileService;

public class LinkReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
        String a = i.getAction();
        boolean up = BluetoothDevice.ACTION_ACL_CONNECTED.equals(a);
        if (!up && !BluetoothDevice.ACTION_ACL_DISCONNECTED.equals(a)) return;
        BluetoothDevice d = i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice.class), buds = Core.buds(c);
        if (d == null || !d.equals(buds)) return;
        HolderService.sync(c);
        TileService.requestListeningState(c, new ComponentName(c, BudsTile.class));
    }
}
