package org.behaviorforge.mobile;

import android.app.Activity;
import android.os.Bundle;
import com.android.billingclient.api.*;
import com.google.android.gms.games.*;
import com.google.android.gms.games.snapshot.*;
import com.google.android.gms.tasks.Task;
import com.google.firebase.FirebaseApp;
import com.google.firebase.analytics.FirebaseAnalytics;
import com.google.firebase.crashlytics.FirebaseCrashlytics;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.*;
import java.util.*;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.nio.charset.StandardCharsets;
import java.io.IOException;

public final class GoogleServices extends GodotPlugin {
    private final Queue<String> events = new ConcurrentLinkedQueue<>();
    private volatile boolean authenticated, consent;
    private BillingClient billing;
    private ProductDetails product;
    private String sku;
    private boolean busy;

    public GoogleServices(Godot godot) { super(godot); }
    @Override public String getPluginName() { return "BFGoogleServices"; }

    private void emit(String action, String result, String key, String value) {
        try {
            JSONObject event = new JSONObject().put("action", action).put("result", result);
            if (key != null) event.put(key, value);
            events.add(event.toString());
        } catch (JSONException impossible) { throw new IllegalStateException(impossible); }
    }
    private void emit(String action, String result) { emit(action, result, null, null); }
    @UsedByGodot public String poll() {
        String next = events.poll();
        return next == null ? "" : next;
    }

    private void purchases(String action, BillingResult result, List<Purchase> list) {
        if (result.getResponseCode() == BillingClient.BillingResponseCode.USER_CANCELED) {
            emit(action, "cancelled");
            return;
        }
        if (result.getResponseCode() != 0 || list == null) { emit(action, "unavailable"); return; }
        for (Purchase p : list) {
            if (!p.getProducts().contains(sku)) continue;
            if (p.getPurchaseState() == Purchase.PurchaseState.PURCHASED) {
                // Only a trusted backend should verify, grant and acknowledge.
                emit(action, "verification_required", "purchase_token", p.getPurchaseToken());
            } else emit(action, "pending");
            return;
        }
        emit(action, "empty");
    }

    @UsedByGodot public void start(String id, int unusedCutoff) {
        runOnHostThread(() -> {
            if (id.isEmpty() || billing != null) { emit("start", "invalid"); return; }
            sku = id;
            billing = BillingClient.newBuilder(getActivity())
                .setListener((r, list) -> purchases("purchase", r, list))
                .enableAutoServiceReconnection()
                .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                .build();
            billing.startConnection(new BillingClientStateListener() {
                public void onBillingServiceDisconnected() { emit("billing", "disconnected"); }
                public void onBillingSetupFinished(BillingResult r) {
                    if (r.getResponseCode() == 0) request("refresh");
                    else { closeBilling(); emit("billing", "unavailable"); }
                }
            });
        });
    }

    private void closeBilling() {
        if (billing != null) billing.endConnection();
        billing = null;
        product = null;
    }
    @Override public void onMainDestroy() { closeBilling(); events.clear(); }

    @UsedByGodot public void request(String action) {
        runOnHostThread(() -> {
            if (billing == null) { emit(action, "unavailable"); return; }
            String type = BillingClient.ProductType.INAPP;
            if (action.equals("refresh") || action.equals("restore")) {
                billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(type).build(),
                    (result, list) -> purchases(action, result, list));
                if (action.equals("restore")) return;
                QueryProductDetailsParams.Product item = QueryProductDetailsParams.Product.newBuilder()
                    .setProductId(sku).setProductType(type).build();
                product = null;
                billing.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder()
                    .setProductList(Collections.singletonList(item)).build(), (r, data) -> {
                    if (r.getResponseCode() == 0) for (ProductDetails p : data.getProductDetailsList()) {
                        if (!sku.equals(p.getProductId()) || p.getOneTimePurchaseOfferDetails() == null) continue;
                        product = p;
                        emit("product", "ready", "price", p.getOneTimePurchaseOfferDetails().getFormattedPrice());
                        return;
                    }
                    emit("product", "unavailable");
                });
            } else if (action.equals("purchase") && product != null) {
                BillingFlowParams.ProductDetailsParams params = BillingFlowParams.ProductDetailsParams
                    .newBuilder().setProductDetails(product).build();
                BillingResult r = billing.launchBillingFlow(getActivity(), BillingFlowParams.newBuilder()
                    .setProductDetailsParamsList(Collections.singletonList(params)).build());
                if (r.getResponseCode() != 0) emit(action, "unavailable");
            } else emit(action, "unavailable");
        });
    }

    @UsedByGodot public boolean gc_status() { return authenticated; }

    private void track(String action, Task<?> task) {
        task.addOnCompleteListener(t -> emit(action, t.isSuccessful() ? "success" : "failed"));
    }

    @UsedByGodot public void game_center(String json) {
        runOnHostThread(() -> {
            Activity a = getActivity();
            try {
                JSONObject data = new JSONObject(json);
                String action = data.getString("action");
                if ("authenticate".equals(action)) {
                    PlayGamesSdk.initialize(a);
                    PlayGames.getGamesSignInClient(a).signIn().addOnCompleteListener(t -> {
                        authenticated = t.isSuccessful() && t.getResult().isAuthenticated();
                        emit(action, authenticated ? "success" : "failed");
                    });
                    return;
                }
                if (!authenticated) { emit(action, "signed_out"); return; }
                switch (action) {
                    case "dashboard":
                        PlayGames.getAchievementsClient(a).getAchievementsIntent()
                            .addOnSuccessListener(a::startActivity).addOnFailureListener(e -> emit(action, "failed"));
                        break;
                    case "leaderboard":
                        PlayGames.getLeaderboardsClient(a).getLeaderboardIntent(data.getString("id"))
                            .addOnSuccessListener(a::startActivity).addOnFailureListener(e -> emit(action, "failed"));
                        break;
                    case "score":
                        track(action, PlayGames.getLeaderboardsClient(a)
                            .submitScoreImmediate(data.getString("id"), data.getLong("score")));
                        break;
                    case "achievement":
                        AchievementsClient client = PlayGames.getAchievementsClient(a);
                        String id = data.getString("id");
                        if (data.has("steps")) track(action, client.setStepsImmediate(id, data.getInt("steps")));
                        else if (data.optDouble("percent", 100) >= 100) track(action, client.unlockImmediate(id));
                        else emit(action, "steps_required");
                        break;
                    default: emit(action, "invalid");
                }
            } catch (JSONException | RuntimeException e) { emit("games", "invalid"); }
        });
    }

    // One named slot, explicit asynchronous reads. Never write on a read.
    @UsedByGodot public void snapshot(String slot, boolean save, String data) {
        runOnHostThread(() -> {
            if (!authenticated || busy || !slot.matches("[A-Za-z0-9_-]{1,80}")) {
                emit("snapshot", "unavailable"); return;
            }
            SnapshotsClient client = PlayGames.getSnapshotsClient(getActivity());
            busy = true;
            client.open(slot, save, SnapshotsClient.RESOLUTION_POLICY_MOST_RECENTLY_MODIFIED)
                .addOnCompleteListener(t -> {
                    if (!t.isSuccessful() || t.getResult().isConflict() || t.getResult().getData() == null) {
                        busy = false; emit("snapshot", "open_failed"); return;
                    }
                    Snapshot s = t.getResult().getData();
                    try {
                        if (save && s.getSnapshotContents().writeBytes(data.getBytes(StandardCharsets.UTF_8))) {
                            client.commitAndClose(s, SnapshotMetadataChange.EMPTY_CHANGE).addOnCompleteListener(done -> {
                                busy = false; emit("snapshot", done.isSuccessful() ? "saved" : "failed");
                            });
                            return;
                        }
                        if (!save) emit("snapshot", "loaded", "data",
                            new String(s.getSnapshotContents().readFully(), StandardCharsets.UTF_8));
                        else emit("snapshot", "failed");
                    } catch (IOException e) { emit("snapshot", "failed"); }
                    client.discardAndClose(s);
                    busy = false;
                });
        });
    }

    @UsedByGodot public boolean available() {
        return getActivity() != null && !FirebaseApp.getApps(getActivity()).isEmpty();
    }
    @UsedByGodot public boolean set_collection(boolean allow) {
        consent = false;
        if (!available()) return false;
        FirebaseAnalytics analytics = FirebaseAnalytics.getInstance(getActivity());
        analytics.setAnalyticsCollectionEnabled(allow);
        FirebaseCrashlytics crashes = FirebaseCrashlytics.getInstance();
        crashes.setCrashlyticsCollectionEnabled(allow);
        if (!allow) { analytics.resetAnalyticsData(); crashes.deleteUnsentReports(); }
        consent = allow;
        return consent;
    }
    @UsedByGodot public void log_event(String name, String json) {
        if (!consent || !available()) return;
        try {
            JSONObject fields = new JSONObject(json);
            Bundle bundle = new Bundle();
            for (Iterator<String> it = fields.keys(); it.hasNext();) {
                String key = it.next();
                Object value = fields.get(key);
                if (value instanceof String) bundle.putString(key, (String)value);
                else if (value instanceof Double) bundle.putDouble(key, (Double)value);
                else if (value instanceof Number) bundle.putLong(key, ((Number)value).longValue());
            }
            FirebaseAnalytics.getInstance(getActivity()).logEvent(name, bundle);
        } catch (JSONException e) { emit("analytics", "invalid"); }
    }
}
