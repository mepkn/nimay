package com.pknspace.nimay;

import android.service.quicksettings.*;
import android.util.Log;
import android.widget.Toast;

public class BudsTile extends TileService {
    @Override public void onStartListening() { show(null); }

    @Override public void onClick() {
        Log.i(Core.TAG, "tile tapped" + (isLocked() ? " while locked" : ""));
        show("Connecting…");
        Core.pull(getApplicationContext(), error -> {
            show(null);
            if (error != null) Toast.makeText(getApplicationContext(), error, Toast.LENGTH_LONG).show();
        });
    }

    private void show(String busy) {
        Tile t = getQsTile();
        if (t == null) return;
        boolean here = Core.allowed(this) && Core.linked(Core.buds(this));
        t.setState(here || busy != null ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        t.setSubtitle(busy != null ? busy : here ? "On this phone" : "Tap to connect");
        t.updateTile();
    }
}
