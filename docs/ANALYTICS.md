# Analytics

Lyr uses **Google Analytics for Firebase** (`firebase_core` + `firebase_analytics`) to
understand how the Android app and the web player are used. Analytics is **on by
default** and can be turned off at any time in **Settings → Data & privacy →
Anonymous usage analytics**. The choice is stored on the device
(`analytics_enabled` in `SharedPreferences`) and is applied to the Firebase SDK
with `setAnalyticsCollectionEnabled(false)`.

Only anonymous, aggregate events are logged. Search queries, track titles,
artist names, server addresses, update URLs and any other user-entered or
personally identifying data are never sent.

## 1. One-time Firebase setup

1. Create a project at <https://console.firebase.google.com> (a Google Analytics
   account is created automatically and linked to a GA4 property).
2. **Add an Android app** with package name `app.lyr.player` (the release
   SHA-1/SHA-256 fingerprints are optional for Analytics) and download
   `google-services.json` into `android/app/google-services.json`.
3. **Add a Web app** in the same project (Project settings → Your apps) and
   copy the config values (`apiKey`, `appId`, `authDomain`, `storageBucket`,
   `messagingSenderId`, `projectId`, `measurementId`).
4. Fill in `lib/firebase_options.dart`:
   - `android`: values from `google-services.json` (`mobilesdk_app_id`,
     `current_key`, `mobilesdk_app_id`, `project_id`, `storage_bucket`,
     `messaging_sender_id`).
   - `web`: values from the Web app config snippet.
   - `lib/firebase_options.dart` must contain the same values as
     `android/app/google-services.json`; mismatches make Dart-side
     initialization fail while the Gradle plugin still injects the file's
     values into the Android resources.

> **Current status:** Android is configured for Firebase project
> `linkus-164606` (`android/app/google-services.json` committed + Android
> values in `lib/firebase_options.dart`). The **web** section still contains
> `REPLACE_` placeholders, so the web player runs analytics in no-op mode
> until a Firebase Web app is added and its config is filled in.

The config values are public client identifiers, not secrets, so
`google-services.json` and `lib/firebase_options.dart` can be committed. If you
prefer not to commit `google-services.json`, store it as a GitHub secret and
decode it to `android/app/google-services.json` in the build workflows before
building; `android/app/build.gradle.kts` applies the Google Services Gradle
plugin only when that file exists.

> **Without configuration:** if `lib/firebase_options.dart` still contains
> placeholders (or `google-services.json` is missing), `AnalyticsService`
> falls back to a no-op backend, the app builds and runs normally, and the
> Settings toggle shows "Google Analytics is not configured in this build".

On the web, `firebase_core_web` 4.x loads the matching Firebase JS SDK modules
dynamically; no `<script>` tags are needed in `web/index.html`.

Alternative: run the FlutterFire CLI (`dart pub global activate flutterfire_cli`
then `flutterfire configure`) to generate `lib/firebase_options.dart`
automatically.

## 2. How it is wired

```
lib/firebase_options.dart          FirebaseOptions for Android + Web (public client config)
lib/data/analytics/analytics_service.dart
                                   AnalyticsService + AnalyticsBackend abstraction;
                                   FirebaseAnalyticsBackend wraps FirebaseAnalytics
lib/bootstrap.dart                 AnalyticsService.create(enabled: settings.analyticsEnabled)
                                   -> Firebase.initializeApp + FirebaseAnalytics.instance
AppServices.analytics              exposed to widgets and controllers
Settings → Data & privacy          toggle calls SettingsController.setAnalyticsEnabled
                                   and AnalyticsService.setEnabled
```

- `AnalyticsService.create()` never throws. Missing config, initialization
  errors or unsupported platforms leave it in no-op mode.
- `logEvent` / `logScreen` are fire-and-forget: failures are swallowed so
  analytics can never affect playback or the UI.
- `AnalyticsBackend` is an interface so unit tests use a fake and never touch
  the Firebase SDK.

## 3. Events logged

| Event | Parameters | Where |
| --- | --- | --- |
| `app_start` | `version`, `build`, `platform` (`android`/`web`) | `bootstrap()` |
| `screen_view` (via `logScreen`) | `screen_name`: `home`, `search`, `library`, `settings` | bottom navigation / `AppShell` |
| `play_track` | `source` (`saavn`, `youtube`, `radio`, `podcasts`, `subsonic`, `local`…), `kind` (`song`/`radio`/`episode`), `live` (0/1) | `PlaybackController` when a track starts |
| `search` | `sources`, `failed_sources`, `result_groups`, `results` | `SearchPage` after results arrive (query text is **not** logged) |
| `download_started` | `source`, `kind` | `DownloadController.download()` |
| `download_completed` | `source`, `kind` | `DownloadController.download()` |
| `download_failed` | `source`, `kind`, `reason` (`no_stream`, `download_error`, `save_error`) | `DownloadController.download()` |
| `update_available` | `from_code`, `to_code` | `UpdateController.checkForUpdates()` |
| `update_downloaded` | `version_code` | `UpdateController.downloadAndInstall()` |
| `update_failed` | `reason` (`update_error`, `install_error`) | `UpdateController.downloadAndInstall()` |

Google Analytics for Firebase also collects its standard automatic events
(`first_open`, `session_start`, `user_engagement`, app lifecycle, etc.) and
coarse device/app information when collection is enabled.

To add an event, call:

```dart
services.analytics.logEvent('my_event', {'some_count': 3});
services.analytics.logScreen('my_screen');
```

Parameter values must be `String` or `num`. Do not pass user content.

## 4. Testing analytics

- **Unit tests:** `test/analytics_service_test.dart` covers forwarding, the
  opt-out switch, persistence and failure swallowing with a fake backend.
- **DebugView (Android):** install a debug or release build with real Firebase
  config and run:

  ```bash
  adb shell setprop debug.firebase.analytics.app app.lyr.player
  ```

  Events appear in Firebase console → Analytics → DebugView within seconds
  (launch the app and play a track, search, or toggle the analytics switch).
  Disable with:

  ```bash
  adb shell setprop debug.firebase.analytics.app .none.
  ```

- **Realtime (Web):** open the GA4 property → Reports → Realtime after
  deploying the web build with the web config filled in.

## 5. Privacy & Play Console disclosure

Because the app now sends analytics, keep these in sync when shipping:

- **In-app:** Settings → Data & privacy describes analytics and has the
  opt-out switch. `README.md` and the About copy no longer claim "no
  analytics".
- **Google Play Data Safety form:** declare that the app collects
  *App activity → App interactions* and *App info and performance* (and
  *Device or other IDs* / approximate location derived by Analytics) for
  **Analytics** purposes, encrypted in transit, and that users can opt out in
  the app (Settings → Data & privacy). Adjust to match what your GA4/Firebase
  setup actually collects.
- **Privacy policy:** if you publish one, disclose Google Analytics for
  Firebase, link Google's privacy policy, and mention the in-app opt-out.
- **GDPR/EEA:** Google Analytics for Firebase may require consent in some
  regions. If you need opt-in consent there, default `analyticsEnabled` to
  `false` for those users or add a consent prompt before calling
  `AnalyticsService.create(enabled: ...)`.
