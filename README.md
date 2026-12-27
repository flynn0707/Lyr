# Lyr

Lyr is a clean, account-free music player for **Android and the web**. It plays JioSaavn songs, albums and charts, audio files from your device, live internet radio, podcasts, and music from your own Subsonic-compatible server — with synced lyrics, playlists, background playback and **signed in-app updates**.

It is an original, from-scratch Flutter project (not a fork, port or copy of another player). See [docs/ROADMAP.md](docs/ROADMAP.md) for the feature map and what comes next.

---

## Features in 1.0

| Area | What you get |
| --- | --- |
| **Music on Home** | Home opens with JioSaavn music (Hindi, English, Punjabi, Tamil, Telugu): **Trending songs**, **Top hits**, **Top charts**, **New albums**, **Playlists for you**, plus **Bollywood hits**, **Punjabi hits**, **Lo-fi & chill** and **English hits** shelves. Open any album, chart or playlist for its songs, search millions of tracks, and stream 320 kbps AAC. Radio, podcasts and local files follow below. |
| **YouTube fallback** | If JioSaavn fails, music moves to YouTube audio automatically: if the mirrors are down, Home shelves and search results are rebuilt from YouTube (labelled "· YouTube"); if a JioSaavn song fails while playing, the same recording is found on YouTube and swapped in without stopping the queue. |
| **Local music** | Add audio files from this device. On Android they are copied into app-private storage and stay available offline; in the browser they stay available for the session. |
| **Live radio** | Top-voted and trending stations, station search, favourite stations — powered by the community [Radio Browser](https://www.radio-browser.info) directory. |
| **Podcasts** | Search shows via Apple's public podcast directory, subscribe, stream episodes straight from RSS feeds, resume episodes where you stopped and mark finished ones. Download episodes for offline listening (Android) and manage them from Library → Downloads. |
| **Your own server** | Connect Navidrome, Gonic, Airsonic, Nextcloud Music or any Subsonic-compatible server. |
| **Lyrics** | Synced (LRC) and plain lyrics from [LRCLIB](https://lrclib.net), auto-scrolling, tap a line to seek, reload on demand. |
| **Library** | Liked songs, playlists (create / rename / delete / add / remove), radio favourites, podcast subscriptions, recently played, and local files. |
| **Player** | Queue, shuffle, repeat (off / all / one), seek, playback speed, sleep timer (timed or end of track), play next / add to queue, full-screen player with live stream support. |
| **Equalizer (Android)** | Uses the phone's system equalizer: presets (Flat, Bass boost, Treble boost, Vocal, Rock, Electronic, Classical), per-band sliders, on/off switch, settings saved across launches. In the player and in Settings → Playback. |
| **Background playback** | Android media notification, lock-screen and headset controls, and the browser's media session state via `audio_service` / `just_audio`. |
| **Resume** | The last queue, track and position come back on launch, paused, without touching the network until you press play. |
| **Offline downloads (Android)** | Save songs from JioSaavn or the YouTube fallback **and** podcast episodes to app storage, play them without a connection, and manage them from Library → Downloads. |
| **Design** | Material 3, light / dark / pure black, six accent colours, responsive layout (bottom navigation on phones, navigation rail on wide screens). |
| **Updates** | Android checks a signed manifest once a day, verifies an Ed25519 signature, downloads the APK for the device's CPU, checks SHA-256 and opens Android's installer. |
| **Analytics** | Google Analytics for Firebase for anonymous usage insights; on by default and can be turned off in Settings → Data & privacy. |
| **Extensibility** | A documented plugin API (`ContentSource`) for adding your own catalogues. |

No accounts. No tracking. Anonymous usage analytics (Google Analytics for Firebase, on by default and switchable off in Settings) help improve the app; library, playlists, history and settings stay on your device.

---

## Quick start

Requirements: Flutter 3.41+ (stable), JDK 17+ and the Android SDK for Android builds. Node 20+ is only needed for the release tooling. The GitHub workflows pin Flutter **3.41.9** so CI, releases and local builds use the same toolchain.

```bash
flutter pub get
flutter run -d chrome        # web
flutter run -d android       # Android device or emulator
flutter test                 # 167 unit, widget and integration tests
flutter analyze              # static analysis
```

Release builds:

```bash
flutter build web --release            # -> build/web
flutter build apk --release            # -> build/app/outputs/flutter-apk/app-release.apk
```

On this machine `android/key.properties` points at the release keystore in `.secrets/lyr-release.jks` (alias `lyr`; passwords in `.secrets/android-signing.txt`), so `flutter build apk --release` is signed with the release key. Without `android/key.properties` the APK falls back to the debug key (fine for local testing; the release workflow never publishes debug-signed builds). Keep `.secrets/` backed up: every future update must be signed with the same key to install over an existing install.

### First-time Android setup on this machine

If `flutter doctor` reports missing command-line tools or unknown licences:

```powershell
flutter doctor --android-licenses
```

The Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 36, build-tools 36.0.0) is already picked up by Flutter. `adb` lives in `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`.

---

## How the app is put together

```
lib/
  main.dart, app.dart, bootstrap.dart   Entry point, DI of services, MaterialApp
  config/app_config.dart                Names, update URL + public key, service endpoints
  models/                               Track, Playlist, PodcastShow, Lyrics, UpdateInfo, ...
  core/
    theme/                              Material 3 light/dark/pure-black themes
    utils/                              LRC parser, formatters, title clean-up
    widgets/                            Artwork, TrackTile, ShowCard, EmptyState, ...
  data/
    sources/                            Plugin API + JioSaavn music, Radio, Podcasts, Subsonic, Local files
    services/                           LRCLIB lyrics + YouTube audio service (fallback)
    storage/                            sembast database (file on native, IndexedDB on web)
    update/                             Signed manifest client, APK installer
  playback/
    play_queue.dart                     Pure queue/shuffle/repeat logic (unit tested)
    music_audio_handler.dart            just_audio + audio_service integration
    playback_controller.dart            App-facing playback API, sleep timer, resume, progress
  state/
    app_services.dart, app_scope.dart   Service container + InheritedWidget
    library_controller.dart             Likes, playlists, history, favourites, progress
    settings_controller.dart            Persisted preferences
    catalog_controller.dart             Home shelves from all sources
    update_controller.dart              Update check / download / install state machine
  ui/
    shell/                              Bottom nav / rail, mini player
    home/ search/ library/ podcasts/ player/ settings/ widgets/
android/                                Android host, media service manifest, updater channel (Kotlin)
tool/                                   Ed25519 keys, signed manifest builder, version bumper
docs/                                   Guides: architecture, plugin API, releases, roadmap
```

State is plain `ChangeNotifier` + `ListenableBuilder` with an `AppScope` `InheritedWidget`; no state-management package is needed. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for data flow details.

---

## How updates work

Opentune-style daily update checks, but without GitHub API rate limits or page scraping:

1. **Build & sign (CI).** Pushing a tag like `v1.1.0` (or running the *Release* workflow) runs analyze + tests, builds signed per-ABI + universal APKs (all with the same `versionCode`) and the web build, writes `update-manifest.json`, signs it with an **Ed25519** key stored only in GitHub Secrets (`update-manifest.sig`), and publishes a GitHub Release with `SHA256SUMS.txt`.
2. **Check (app).** Once a day (and on demand from Settings) the Android app fetches `update-manifest.json` and `update-manifest.sig` from `https://github.com/flynn0707/Lyr/releases/latest/download/` (the default baked into `AppConfig.updateManifestUrl`) — static files, no API, no rate limits — and verifies the signature **before trusting any field**.
3. **Download & verify.** If `versionCode` is newer, the app picks the asset matching the phone's ABI (falling back to `universal`), streams it to app storage, and checks the file's SHA-256 against the signed manifest.
4. **Install.** The APK path is passed to a small Kotlin `MethodChannel` that commits a `PackageInstaller` session. Android shows its own confirmation, and only installs it because it is signed with the same release key as the installed app.

On the web there is nothing to install: the deployed site is always the latest version.

Step-by-step setup (keys, GitHub secrets, cutting a release, key rotation) is in **[docs/RELEASING.md](docs/RELEASING.md)**.

> **Update channel configured for this repo.** `AppConfig.updateManifestUrl` defaults to `https://github.com/flynn0707/Lyr/releases/latest/download/update-manifest.json`, the GitHub secrets (`UPDATE_SIGNING_KEY`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) are set, and the release keystore lives in `.secrets/lyr-release.jks` (base64 copy in `.secrets/lyr-release.jks.base64.txt`, credentials in `.secrets/android-signing.txt`; all git-ignored). The Ed25519 update-signing key in `.secrets/` matches the public key embedded in `lib/config/app_config.dart`.

---

## Adding your own source

Implement `ContentSource` (see `lib/data/sources/content_source.dart`), register it in `bootstrap()` and Home + Search pick it up automatically. Full walkthrough and an example: [docs/PLUGIN_API.md](docs/PLUGIN_API.md) and `examples/custom_source.dart`.

---

## Android notes

- `android:usesCleartextTraffic="true"` is enabled because many public radio streams and self-hosted servers only offer plain HTTP. Prefer HTTPS where possible.
- The manifest declares `INTERNET`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS` and `REQUEST_INSTALL_PACKAGES` (only for the in-app updater).
- Minimum SDK, target and compile SDK follow Flutter's defaults for the installed Flutter version.

## Web notes

- Radio, LRCLIB and the Apple podcast directory send CORS headers, so search and playback work directly from the browser. Some podcast RSS feeds do not allow cross-origin reads; the show page shows a clear message if a feed is blocked.
- Browser-local audio files use a `blob:` URL that lives until the page is reloaded; after a reload those entries are dropped from the library (the UI explains this on the "On this device" page).
- JioSaavn is reached through CORS-enabled community mirrors, so songs, albums, charts and playback links work directly from the browser too (audio streams from the Saavn CDN without CORS). Requests try the primary mirror, the fallback mirror and then extra community mirrors (`AppConfig.saavnExtraApiBases`); when the Home modules endpoint is unavailable, the playlist and album shelves are built from catalogue searches instead.
- On the web the YouTube fallback uses Invidious API instances (`AppConfig.invidiousApiBase`, overridable with `--dart-define=INVIDIOUS_API_BASE=...`, plus fallback instances) because YouTube's own endpoints block browser cross-origin calls. Override the Saavn mirrors with `--dart-define=SAAVN_API_BASE=...` and `--dart-define=SAAVN_FALLBACK_API_BASE=...` (extra mirrors are listed in `AppConfig.saavnExtraApiBases`).
- Station logos and artwork are loaded with an HTML `<img>` fallback because many stations do not send CORS headers. On an HTTPS site browsers block plain `http://` audio streams (mixed content), so prefer HTTPS stations; the Android app allows both.
- Your own Subsonic server works in the browser only if the server allows CORS requests from the web app's origin.

## Renaming

The app is called **Lyr** (Dart package `lyr`, Android application id `app.lyr.player`). If you ever rename it, update these places:

1. `lib/config/app_config.dart`: `appName`, `appSlug`, `androidPackage`, `tagline`.
2. `android/app/src/main/AndroidManifest.xml`: `android:label`.
3. `android/app/build.gradle.kts`: `namespace` and `applicationId`, then move `android/app/src/main/kotlin/app/lyr/player/` to the matching package and update the `package` lines in `MainActivity.kt` and `ApkInstallReceiver.kt`, plus the `app.lyr/updater` channel name in `lib/data/update/update_installer_io.dart` and `MainActivity.kt`.
4. `pubspec.yaml`: `name` (and `package:lyr/` imports across `lib/`, `test/`, `tool/`, `examples/`), `description`.
5. `tool/make_manifest.mjs` / workflows: default `--slug` (`lyr`) and asset names.
6. Launcher icon art lives in `assets/icon/`; regenerate it after editing `tool/make_icon.py` with `python tool/make_icon.py` and `dart run flutter_launcher_icons`.

## Legal & privacy

- Lyr hosts no music. It plays files on your device and streams from sources you choose (Radio Browser stations, podcast RSS feeds, your own server, or a source plugin you add).
- It is not affiliated with or endorsed by Radio Browser, Apple, LRCLIB, Subsonic, Navidrome or any other service named in the app. Third-party names belong to their owners.
- **Songs & albums** come from JioSaavn through community-run REST mirrors (`AppConfig.saavnApiBase`, overridable with `--dart-define=SAAVN_API_BASE=...`, plus a fallback mirror and extra community mirrors). Lyr is not affiliated with JioSaavn, hosts nothing itself, and the mirrors are unofficial so they can change or go offline; streaming is subject to JioSaavn's terms and the copyright law where you live. To ship without this source, remove `SaavnSource` from `lib/bootstrap.dart`.
- **YouTube audio fallback**: when JioSaavn fails, Lyr uses YouTube's audio-only streams (InnerTube directly on Android; CORS-enabled Invidious API instances in the browser). YouTube's Terms of Service do not permit unofficial stream extraction and these endpoints can change or be blocked at any time; use it only where you accept that risk. The fallback is wired in `lib/bootstrap.dart` and `lib/data/sources/saavn_source.dart` — remove `YouTubeAudioService` there to ship without it.
- Radio Browser, podcasts, LRCLIB and Subsonic servers are the other sources; Home keeps a music-first catalogue through JioSaavn and the YouTube fallback. If you add your own source plugin, you are responsible for complying with that source's terms and local law.
- No accounts, no tracking of who you are. Anonymous usage analytics (Google Analytics for Firebase: app starts, screen views, play source counts, anonymous search/download/update metrics) are collected on Android and web unless you turn them off in Settings → Data & privacy. Search queries, track titles and server details are never sent to analytics. Other outbound requests are the ones needed to search/browse/stream from your enabled sources, fetch lyrics and check for updates.

## More docs

- [Architecture](docs/ARCHITECTURE.md)
- [Analytics](docs/ANALYTICS.md)
- [Source plugin API](docs/PLUGIN_API.md)
- [Releasing & signed updates](docs/RELEASING.md)
- [Roadmap and feature map](docs/ROADMAP.md)
