<img src="example/icon.svg" width="82" alt="Linked mobile services">

# Godot Mobile Services

[![Build](https://github.com/BehaviorForge/godot-mobile-services/actions/workflows/build.yml/badge.svg)](https://github.com/BehaviorForge/godot-mobile-services/actions/workflows/build.yml)

## Install from a release

Download the plugin ZIP and SHA256SUMS from [Releases](https://github.com/BehaviorForge/godot-mobile-services/releases). Verify with `shasum -a 256 -c SHA256SUMS` from the download directory. Extract the ZIP next to project.godot. It contains addons/mobile_services and ios/plugins/MobileServices. Enable the plugin in the editor for Android Gradle builds or the iOS export preset for Apple devices. Use the source checkout for the demo.

Native mobile features for Godot 4.7.2, with a small GDScript adapter and an example project. Integration preview. Both libraries have been compiled locally. Device integration and store transactions still need testing in your own app.

| Capability | iOS 16+ (arm64 device) | Android |
| --- | --- | --- |
| Share plain text | System share sheet | System chooser |
| Ask for a review | StoreKit prompt, once per app version | Open Play listing |
| Memory / thermal state | Process footprint / Apple thermal state | PSS / Android thermal state on API 29+ |
| Purchases | One StoreKit 2 non-consumable, restore | Play Billing + backend verification (optional) |
| Achievements and scores | Game Center | Play Games (optional) |
| Cloud saves | iCloud key-value storage | Play Games snapshots (optional) |
| Audio category | Playback or ambient | Firebase Analytics and Crashlytics (optional) |
| Optional diagnostics | Firebase Analytics and Crashlytics | Unsupported |

## Try it

Open `example/project.godot`. Desktop leaves the native buttons disabled. To run the desktop smoke test from the repository root:

```sh
godot --headless --path example --import
godot --headless --path example --script test.gd
```

Copy `example/addons/mobile_services` to your project's addons directory after building. The adapter does not prompt, authenticate or start purchases on load.

```gdscript
const Services = preload("res://addons/mobile_services/services.gd")

func _on_share_pressed() -> void:
    if Services.supports(&"share_text"):
        Services.share_text("Try this game!")
```

Call `review()` from a user action. A true return indicates a request, never proof of a review or share. Sample `memory_mb()` and `thermal_state()` occasionally. Both return -1 when unavailable. The two platforms use different metrics and thermal scales.

## Android

Install JDK 17+ (tested with 21), Android SDK platform 35 and the matching Godot Android export template. Set ANDROID_HOME and GODOT_ANDROID_TEMPLATE to the SDK directory and the full path of android_source.zip. Run `./android/build.sh`. Override ANDROID_API to select a different installed compile platform. The script uses javac, jar, unzip and zip. It compiles against the template without bundling the engine.

Enable Mobile Services under Project Settings → Plugins. Install the Android build template and enable Gradle Build in the Android export preset. The export plugin adds MobileServices.aar to debug and release builds. The example uses no additional permissions.

### Optional Android Google services

The default Android plugin does not link Google services. To build the optional library from source, run `python3 android/google/build.py` after the core build. Both AARs are included in the release. Set the following in project.godot only after configuring the host:

```ini
[mobile_services]
android/google=true
```

This enables **all** Google dependencies in the Gradle export. Configure your own Games project ID (com.google.android.gms.games.APP_ID metadata referencing a string resource), linked package and signing certificate, Play Console products, Firebase Android resources and Crashlytics Gradle integration in your custom Android template. Keep automatic collection disabled in the merged manifest. No secrets or app IDs are supplied. Without this configuration leave the flag off.

Use the same invoke and poll calls as below. Android uses its own product ID and ignores the Apple build cutoff. Only offer a purchase after receiving the price and connecting your **own backend**. A verification_required event includes purchase_token. Send it securely to your backend for verification, account binding, idempotent fulfillment and acknowledgment. Never log the token. Pending or empty results do not prove entitlement. Query refresh after resuming. No backend is bundled.

Authenticate explicitly via game_center. The dashboard opens achievements. Use steps for incremental achievements and percent=100 for unlock. For cloud saves invoke snapshot with [slot, true, text] or [slot, false, ""] after authentication. Use a 1–80 character alphanumeric slot with optional hyphens and underscores. Poll for snapshot / saved or loaded (data field). Play resolves conflicts using the most recently modified snapshot. Keep local backups. Cloud data is platform-specific.

## iOS

Use Xcode on macOS and the Godot source matching your device export templates. Generate the headers first, for example by building the iOS template from that source with SCons. Set GODOT_SOURCE to the source root and run `./ios/build.sh`. Copy the generated `example/ios/plugins/MobileServices/` folder to the same relative location in your project and enable MobileServices in the iOS export preset. Use iOS 16 or newer. No simulator binaries are generated.

Use the native singleton via `Services.invoke(method, args, fallback)`. Check `Services.supports(method)` before showing platform-specific buttons.

- **StoreKit** — call `start` with [product_id, 0] once. A positive second argument optionally grants access for verified production installs with an original numeric build below it. Use only with monotonically increasing numeric build numbers. Drain `poll` until it returns an empty string. Decode each JSON message with JSON.parse_string. Fields are action, result and price. Access results are owned, early, trial or unverified. Only owned and early grant access. Wait for product / ready before offering purchase. Pass ["purchase"], ["restore"] or ["refresh"] to `request`. Only restore on explicit request. Test cancellation, pending approval and revocation in sandbox.
- **Game Center** — enable the capability. Pass one JSON string to `game_center`, e.g. `[JSON.stringify({"action":"authenticate"})]` on a tap. Check `gc_status` before using dashboard, leaderboard (id), achievement (id, percent) or score (id, score). Use full identifiers from your app. Submissions are asynchronous and have no durable retry queue.
- **Cloud** — enable iCloud key-value storage. Pass a compact string to `cloud_save`. Each installation writes its own slot. `cloud_list` returns JSON containing an array of strings or an empty string when unavailable. Include a schema version and timestamp. The host resolves conflicts. A local write does not confirm remote delivery.
- **Audio** — call `silent_playback` with [true] to select playback with mixing, [false] for ambient. Godot retains session activation.
- **Diagnostics** — optional. Link FirebaseCore, Analytics and optionally Crashlytics in the exported app. Supply your own GoogleService-Info.plist and disable automatic Analytics and Crashlytics collection in Info.plist before launch. Check `Services.invoke("available")`. Pass [true] to `set_collection` after consent and [false] on withdrawal. Pass [event_name, JSON.stringify(parameters)] to `log_event` with flat scalar parameters. The host owns consent persistence, disclosure and symbol upload.

See [dependency notes](DEPENDENCIES.md) before distribution.
