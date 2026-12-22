package org.behaviorforge.mobile;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Debug;
import android.os.PowerManager;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

public final class MobileServices extends GodotPlugin {
    public MobileServices(Godot godot) { super(godot); }

    @Override public String getPluginName() { return "MobileServices"; }

    @UsedByGodot public boolean share_text(String text) {
        Activity activity = getActivity();
        if (activity == null || text == null || text.trim().isEmpty()) return false;
        activity.runOnUiThread(() -> {
            if (activity.isFinishing() || activity.isDestroyed()) return;
            Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, text);
            try {
                activity.startActivity(Intent.createChooser(send, null));
            } catch (ActivityNotFoundException ignored) {
                // Some managed devices disable sharing.
            }
        });
        return true;
    }

    @UsedByGodot public boolean review() {
        Activity activity = getActivity();
        if (activity == null) return false;
        activity.runOnUiThread(() -> {
            if (activity.isFinishing() || activity.isDestroyed()) return;
            Uri listing = Uri.parse("https://play.google.com/store/apps/details")
                .buildUpon().appendQueryParameter("id", activity.getPackageName()).build();
            try {
                activity.startActivity(new Intent(Intent.ACTION_VIEW, listing));
            } catch (ActivityNotFoundException ignored) {
                // No browser or store installed.
            }
        });
        return true;
    }

    @UsedByGodot public int memory_mb() { return (int) (Debug.getPss() / 1024); }

    @UsedByGodot public int thermal_state() {
        Activity activity = getActivity();
        if (activity == null || Build.VERSION.SDK_INT < 29) return -1;
        PowerManager power = activity.getSystemService(PowerManager.class);
        return power == null ? -1 : power.getCurrentThermalStatus();
    }
}
