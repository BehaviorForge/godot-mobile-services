# Dependency and distribution notes

This repository contains source code. The scripts use locally installed development tools and SDKs. Build outputs, credentials, signing profiles, cloud configuration and third-party SDK binaries are excluded.

- [Godot](https://godotengine.org/license/) uses MIT. Preserve its copyright and license when redistributing the engine. Check the notices for components in your actual export template.
- [Xcode and Apple SDKs](https://www.apple.com/legal/sla/docs/xcode.pdf) are subject to Apple's agreements. Install them locally. Distribution and use of Apple services require your own applicable agreements and capabilities.
- [Android SDK](https://developer.android.com/studio/terms) is obtained separately under Google's terms. The build uses android.jar and the Godot template as compile-time inputs only.
- [Firebase Apple SDK repository](https://github.com/firebase/firebase-ios-sdk/blob/main/LICENSE) uses Apache-2.0 for its covered sources. The optional runtime adapter embeds no Firebase SDK. Review the licenses, terms, privacy disclosures and notices for the actual products and transitive binaries selected by your app, including Google Analytics.

These dependency licenses do not grant rights to the original plugin code. No separate reuse license is granted yet.

The opt-in Android build downloads compile-time inputs listed in android/google/dependencies.lock from Google Maven. Their code is excluded from the AAR. The consuming Gradle app resolves Google Play Billing, Play Games Services and Firebase with transitive dependencies. Review [Google Play SDK terms](https://developers.google.com/android/guides/terms), [Firebase terms](https://firebase.google.com/terms) and your Play Console agreements before distribution.
