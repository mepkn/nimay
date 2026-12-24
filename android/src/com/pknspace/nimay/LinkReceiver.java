package com.pknspace.nimay;

import android.bluetooth.BluetoothA2dp;
import android.bluetooth.BluetoothDevice;
import android.content.*;
import android.service.quicksettings.TileService;
import java.util.Set;

public class LinkReceiver extends BroadcastReceiver {
    private static final Set<String> ACTIONS = Set.of(BluetoothDevice.ACTION_ACL_CONNECTED,
            BluetoothDevice.ACTION_ACL_DISCONNECTED, BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED);

    @Override public void onReceive(Context c, Intent i) {
        if (Intent.ACTION_MY_PACKAGE_REPLACED.equals(i.getAction())) { // updating stopped the service
            HolderService.sync(c);
            return;
        }
        // A2DP too: while pairing, ACL_CONNECTED comes before the buds count as paired, so buds() misses them.
        if (!ACTIONS.contains(i.getAction())) return;
        BluetoothDevice d = i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice.class), buds = Core.buds(c);
        if (d == null || !d.equals(buds)) return;
        HolderService.sync(c);
        TileService.requestListeningState(c, new ComponentName(c, BudsTile.class));
    }
}
