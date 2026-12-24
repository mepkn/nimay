package com.pknspace.nimay;

import android.app.PendingIntent;
import android.content.*;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import java.io.*;
import java.net.HttpURLConnection;
import java.net.URL;
import org.json.*;

/**
 * Release builds have the short commit SHA they were made from as their version name and releases are
 * tagged with it, so a different tag on the latest release means an update. Worker threads only.
 */
final class Updater {
    record Release(String tag, String url) { }
    static final String INSTALLED = "com.pknspace.nimay.INSTALL_STATUS";
    private static final String ASSET = "nimay.apk";

    static String version(Context c) {
        try { return c.getPackageManager().getPackageInfo(c.getPackageName(), 0).versionName; }
        catch (PackageManager.NameNotFoundException e) { throw new IllegalStateException(e); }
    }

    /** The newer release, or null when this is the latest. */
    static Release check(Context c) throws IOException, JSONException {
        JSONObject r;
        try (InputStream in = open("https://api.github.com/repos/mepkn/nimay/releases/latest")) {
            r = new JSONObject(new String(in.readAllBytes(), "UTF-8"));
        }
        String tag = r.getString("tag_name");
        if (tag.equals(version(c))) return null;
        JSONArray a = r.getJSONArray("assets");
        for (int i = 0; i < a.length(); i++)
            if (a.getJSONObject(i).getString("name").equals(ASSET))
                return new Release(tag, a.getJSONObject(i).getString("browser_download_url"));
        throw new IOException("Release " + tag + " has no " + ASSET);
    }

    /** Hands the APK straight to Android's installer; what it says arrives as an INSTALLED broadcast. */
    static void install(Context c, Release r) throws IOException {
        PackageInstaller installer = c.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams p = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        p.setAppPackageName(c.getPackageName());
        int id = installer.createSession(p);
        try (PackageInstaller.Session s = installer.openSession(id)) {
            try (InputStream in = open(r.url()); OutputStream out = s.openWrite(ASSET, 0, -1)) {
                in.transferTo(out);
                s.fsync(out);
            }
            s.commit(PendingIntent.getBroadcast(c, id, new Intent(INSTALLED).setPackage(c.getPackageName()),
                    PendingIntent.FLAG_MUTABLE | PendingIntent.FLAG_UPDATE_CURRENT).getIntentSender());
        } catch (IOException | RuntimeException e) {
            try { installer.abandonSession(id); } catch (RuntimeException gone) { /* already closed */ }
            throw e;
        }
    }

    private static InputStream open(String url) throws IOException {
        HttpURLConnection h = (HttpURLConnection) new URL(url).openConnection();
        h.setConnectTimeout(15_000);
        h.setReadTimeout(30_000);
        if (h.getResponseCode() != 200) throw new IOException("GitHub answered " + h.getResponseCode());
        return h.getInputStream();
    }
}
