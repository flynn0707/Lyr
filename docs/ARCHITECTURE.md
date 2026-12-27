# Architecture

Lyr is a single Flutter codebase targeting **Android** and **web**. Everything that touches the platform is isolated behind small adapters or conditional imports so the same UI and logic run on both.

## Layers

```
┌──────────────────────── UI (lib/ui, lib/core/widgets) ───────────────────────┐
│  AppShell (nav + MiniPlayer)  Home  Search  Library  Podcasts  Player       │
│  Settings  Widgets (TrackTile, ShowCard, Artwork, sheets, dialogs)           │
└───────────────▲───────────────────────────────▲──────────────────────────────┘
                │ ListenableBuilder              │ AppScope.of(context)
┌───────────────┴───────────────┐ ┌─────────────┴──────────────────────────────┐
│ State (lib/state)             │ │ Playback (lib/playback)                    │
│  SettingsController           │ │  PlaybackController ──► MusicAudioHandler  │
│  LibraryController            │ │      │ sleep timer, resume, progress,     │
│  CatalogController            │ │      │ history, error snackbars          │
│  UpdateController             │ │      └──► just_audio AudioPlayer          │
│  AppServices / AppScope       │ │           + audio_service BaseAudioHandler│
└───────────────┬───────────────┘ └─────────────┬──────────────────────────────┘
                │                               │
┌───────────────▼───────────────────────────────▼──────────────────────────────┐
│ Data (lib/data)                                                              │
│  sources/  ContentSource plugin API                                          │
│            RadioBrowserSource · PodcastSource · SubsonicSource · LocalFiles  │
│            SourceRegistry (resolve expiring URLs)                            │
│  services/ LyricsService (LRCLIB)                                            │
│  storage/  sembast: file (dart:io) or IndexedDB (web)                        │
│  update/   UpdateService (signed manifest) · UpdateInstaller (APK + hash)    │
└──────────────────────────────────────────────────────────────────────────────┘
```

## State management

- No third-party state-management package. Controllers extend `ChangeNotifier`.
- `bootstrap()` creates `AppServices` (all long-lived controllers, sources and preferences) once and passes them to `LyrApp`.
- `AppScope` (an `InheritedWidget`) exposes `AppServices`. `AppScope.read(context)` is used inside callbacks; `AppScope.of(context)` inside `build`.
- Widgets subscribe with `ListenableBuilder(listenable: ...)`. `LyrApp` rebuilds the theme when `SettingsController` changes; pages listen to the controllers they show.

### Controllers

| Controller | Responsibility |
| --- | --- |
| `SettingsController` | Theme mode, accent, pure black, persist-session switch, analytics opt-out, Subsonic config, recent searches, last update check, skipped version. Persisted in `SharedPreferences`. |
| `LibraryController` | In-memory lists + write-through to sembast: liked songs, playlists, history (max 300, unique tracks, newest first), local files, radio favourites, podcast subscriptions, episode progress. |
| `CatalogController` | Loads Home shelves from every available source in parallel with a 25 s timeout. One failing source does not block others; errors are kept per source. |
| `UpdateController` | State machine: `idle → checking → available / upToDate / error → downloading → readyToInstall`. Also exposes `skipAvailableUpdate()`. |
| `PlaybackController` | App-facing playback API (see below). |

## Playback

```
UI ──► PlaybackController ──► MusicAudioHandler (BaseAudioHandler + SeekHandler)
                                    │
                                    ├─ just_audio AudioPlayer (one source at a time)
                                    ├─ audio_service playbackState / mediaItem / queue
                                    └─ PlayOrder (pure queue logic)
```

- **`MusicAudioHandler`** owns the `AudioPlayer` and the track list. It broadcasts `PlaybackState` (controls, buffering/ready state, position, repeat and shuffle mode, queue index) so Android's media notification, lock screen, headset buttons and the browser's media session stay in sync.
- **`PlayOrder`** (`play_queue.dart`) is pure Dart: linear and shuffled orders (current track always first when shuffle is toggled), repeat off/all/one, previous/next resolution, insert-next and append. It has no Flutter or audio dependencies and is covered by unit tests.
- **Queue model.** Every playable thing — song, live radio station, podcast episode — is a `Track`. Radio stations are `isLive` and cannot be seeked; episodes remember their position.
- **Completion.** When a track finishes, the handler asks `PlayOrder` for the next index (honouring repeat-one/all), reloads the next source and publishes an auto-advance tick. When the queue ends it pauses and reports `completed`.
- **Errors.** `PlayerException`s from `setAudioSource`, `play()` and `playbackEventStream` are mapped to friendly messages in `errorNotifier`; `AppShell` shows them as snackbars and `PlaybackController.consumeError()` clears them.
- **Resume.** `PlaybackController` listens to state/position, saves `{tracks, index, positionMs, repeat}` to `SharedPreferences` every 5 s while playing and on pause, and restores it paused via `restoreQueue` at startup (no network until Play). Queues containing browser `blob:` URLs are not persisted.
- **Podcast progress.** While an episode plays, the saved position is flushed every ~5 s, when switching tracks and when pausing. Finishing an episode clears the progress, which shows as "played".
- **Sleep timer.** A timed timer pauses playback when it fires; "end of track" pauses as soon as the auto-advance tick fires.
- **YouTube fallback.** `YouTubeAudioService` (`lib/data/services/youtube_audio_service.dart`) is the safety net when JioSaavn fails:
  - **Search**: InnerTube `/youtubei/v1/search` (WEB client) on Android; Invidious `/api/v1/search` on web (InnerTube has no CORS headers) or when InnerTube fails.
  - **Streams**: InnerTube `/youtubei/v1/player` with the `ANDROID_VR` client returns direct audio-only `adaptiveFormats` (no cipher); Invidious `/api/v1/videos/<id>` is the fallback (and the web transport). The highest-bitrate `audio/mp4` is preferred (AAC plays on Android, Chrome and Safari), then Opus; resolved URLs are cached for 20 minutes.
  - **Home/Search fallback**: `SaavnSource` rebuilds its shelves from YouTube searches (titled `<name> · YouTube`) when every Saavn mirror fails, and returns a `Songs · YouTube` group when Saavn search fails or finds no songs.
  - **Playback fallback**: `MusicAudioHandler` has a `fallbackResolver` hook. If loading a `saavn` track fails (`setAudioSource`, `play()` or a playback-stream error), it calls `youtube.fallbackForTrack(track)`: YouTube is searched with the cleaned title + first artists, `bestMatch` scores title-word overlap, artist names, duration proximity and penalises karaoke/cover/reaction/teaser videos, then the result's audio URL is resolved. The replacement keeps the original title/artist/album/artwork (so the queue does not jump) with `id: youtube:<videoId>` and `sourceId: youtube`. Each track gets one fallback attempt; if it also fails the normal error message is shown.
  - `youtube:<videoId>` tracks (from fallback shelves/search) use a lazy `youtube://<videoId>` URI that `bootstrap`'s `trackResolver` resolves to the real stream right before playback.
- **Offline downloads (Android).** `DownloadController` downloads **songs and podcast episodes** — every non-live, non-local track's menu offers it. JioSaavn, podcast and Subsonic tracks have direct HTTP(S) URLs and stream straight into `DownloadFileStore` (conditional import: native version writes `downloads/<id>.<ext>` via a `.part` file; web version reports the feature as unsupported). YouTube-fallback songs use a lazy `youtube://<videoId>` URI, so the controller first calls its `streamResolver` (`YouTubeAudioService.resolveTrack`) to get a fresh audio stream URL, then downloads that; if no stream can be resolved the download fails with a clear message. Each finished file is recorded as a `DownloadedEpisode` (track snapshot + file URI + size + date) in the library. Files are only renamed into place after a complete response; a truncated body (received bytes < Content-Length), HTTP error, empty file or broken connection throws `DownloadException`, removes the partial file and surfaces a retryable error in the track menu. The bootstrap track resolver swaps a downloaded track's remote URL for its local `file://` URI (keeping the original URL — or `youtube://` placeholder — in `extra['remoteUri']`, so saved queues/likes/history fall back to streaming or fresh YouTube resolution if the download is later removed). Missing files are cleaned up on launch. Tested with real `HttpServer` integration tests (`test/download_file_store_test.dart`, `test/download_end_to_end_test.dart`) plus controller tests for Saavn songs, lazy YouTube songs and resolution failures.
- **Android setup.** `MainActivity` extends `AudioServiceActivity`; the manifest declares `com.ryanheise.audioservice.AudioService` (`mediaPlayback` foreground type) and `MediaButtonReceiver`. `AudioSession` is configured for music.
- **Equalizer (Android).** `EqualizerSupport` (conditional import: `equalizer_support_io.dart` on native, `equalizer_support_stub.dart` on web) creates a `just_audio` `AndroidEqualizer` and hands an `AudioPipeline` to the player before it is constructed. `EqualizerController` waits for the device bands (available after the player first activates its effects), restores saved preset/gains from `SharedPreferences`, and applies changes live. Preset curves are pure functions in `equalizer_presets.dart` interpolated on a log-frequency axis so they fit any number of device bands. On the web the sheet explains the feature is Android-only.
- **Web setup.** `AudioService.init` is skipped; the handler is constructed directly and `just_audio` plays through the browser's audio element.

## Sources (plugin API)

`ContentSource` exposes `id`, `name`, `description`, `icon`, `isAvailable`, `homeSections()`, `search(query)`, an optional `resolve(track)` hook for expiring stream URLs, and `collectionTracks(collection)` for albums/playlists. `HomeSection` and `SearchGroup` carry `tracks`, `shows` (podcasts) and `collections` (`MusicCollection` — albums and playlists opened in `CollectionPage`). `SourceRegistry` holds registered sources and resolves tracks before playback. **Registration order in `bootstrap()` is the display order on Home and in Search** — JioSaavn is registered first so music leads the page.

| Source | Backend | Notes |
| --- | --- | --- |
| `saavn` | Community JioSaavn REST mirrors (CORS enabled) | Requests try the primary mirror, the fallback mirror, then `AppConfig.saavnExtraApiBases`; the last healthy mirror is remembered and tried first. Home modules give Top charts / New albums / Playlists for you; when `/modules` is unavailable the playlist and album shelves are built from catalogue searches. Trending songs (which arrive without stream URLs) are completed from `/songs/<id>`. Five shelf searches (top hits, Bollywood, Punjabi, Lo-fi, English hits) run in parallel and are de-duplicated by title + artist. Search returns songs + albums; `collectionTracks` loads `/albums?id=` or `/playlists?id=` songs; `resolve` refreshes a stream URL via `/songs/<id>`. Songs stream as 320 kbps AAC from the Saavn CDN. |
| `radio` | `de1.api.radio-browser.info` JSON API | Live streams (`isLive`), CORS enabled, no key. |
| `podcasts` | iTunes Search API + show RSS feeds | Shows come from the directory; episodes are parsed from RSS with `package:xml`; cached per show for the session. |
| `subsonic` | Subsonic REST API 1.16.1 (`f=json`) | Token auth `md5(password + salt)`; stream and cover URLs are built on demand; availability follows the saved config. |
| `local` | Device files via `file_picker` | Android copies files into app documents (`music/`); web keeps the picker's `blob:` URL for the session. |

All sources are registered in `lib/bootstrap.dart`; third-party plugins use the same `sources.register(...)` call.

## Storage

- **Library** — [sembast](https://pub.dev/packages/sembast): `databaseFactoryIo` with a file under application support on native, `databaseFactoryWeb` (IndexedDB) on web. Stores: `liked`, `playlists`, `history`, `local_tracks`, `radio_favorites`, `podcast_subscriptions`, `episode_progress`, `downloads`.
- **Liked songs and history** use zero-padded microsecond timestamp keys so string order equals time order (newest first on load).
- **Playlists** store full `Track` snapshots, so radio stations, podcast episodes and server tracks can live in playlists too.
- **Settings** — `SharedPreferences` (also used on web via `localStorage`).

## Analytics

```
lib/firebase_options.dart            FirebaseOptions for Android + Web (public client config)
lib/data/analytics/analytics_service.dart
                                     AnalyticsService (opt-out aware, failure-proof) +
                                     FirebaseAnalyticsBackend around FirebaseAnalytics
bootstrap()                          AnalyticsService.create(enabled: settings.analyticsEnabled)
Settings → Data & privacy            toggle -> SettingsController.setAnalyticsEnabled
                                     + AnalyticsService.setEnabled -> setAnalyticsCollectionEnabled
```

- **On by default, opt-out:** the preference `analytics_enabled` defaults to `true`; turning it off persists the choice and calls `setAnalyticsCollectionEnabled(false)`.
- **Anonymous events only:** `app_start`, `screen_view` (home/search/library/settings), `play_track` (source/kind/live), `search` (counts only, never the query), `download_started`/`download_completed`/`download_failed` (source/kind/reason), `update_available`/`update_downloaded`/`update_failed` (version codes/reason). No titles, artists, queries, server addresses or user identifiers are logged.
- **Never breaks the app:** `AnalyticsService.create()` catches Firebase init errors and runs no-op when `lib/firebase_options.dart` still has placeholders; event calls are fire-and-forget and swallow SDK errors. `AnalyticsBackend` is an interface so tests use a fake.
- **Android:** `android/app/build.gradle.kts` applies `com.google.gms.google-services` only when `android/app/google-services.json` exists; `firebase_core` 5 / Firebase BoM 35 requires minSdk 24 (already the app's minimum).
- **Web:** `firebase_core_web` 4.x loads Firebase JS SDK 13.1.0 modules dynamically; no script tags in `web/index.html`.
- Setup, event table and Play Data Safety notes: [ANALYTICS.md](ANALYTICS.md).

## Updates

```
tool/update_keys.mjs       generates Ed25519 key pair (private key stays in GitHub Secrets)
tool/make_manifest.mjs     copies APKs to dist/, hashes them, writes update-manifest.json,
                           signs the exact bytes -> update-manifest.sig
app UpdateService          fetches manifest + update-manifest.sig (derived by replacing .json with .sig), verifies Ed25519 over the exact bytes,
                           parses UpdateInfo only after the signature is valid
app UpdateInstaller (io)   picks ABI asset (exact match, else universal), streams to
                           external files dir/updates/, verifies SHA-256, calls MethodChannel
MainActivity.kt            PackageInstaller session (MODE_FULL_INSTALL) + PendingIntent
ApkInstallReceiver.kt      receives STATUS_PENDING_USER_ACTION and launches EXTRA_INTENT (the system confirmation UI)
```

- The manifest URL is a compile-time define (`UPDATE_MANIFEST_URL`) whose default in `AppConfig` is `https://github.com/flynn0707/Lyr/releases/latest/download/update-manifest.json` (the release workflow passes the same URL explicitly), a static asset URL with no API rate limit. Override it with `--dart-define=UPDATE_MANIFEST_URL=...` for forks or test channels.
- Per-ABI release APKs are built individually with `flutter build apk --release --target-platform …` rather than `--split-per-abi`. Flutter's ABI split feature offsets each APK's `versionCode` (armeabi-v7a `+1000`, arm64-v8a `+2000`, x86_64 `+4000`), which would make the installed split build (`2001`) appear newer than the next manifest (`2`) and silently suppress updates. The release workflow checks every APK's `versionCode` against the pubspec build number and rejects split-offset builds.
- The manifest signature is checked **before** JSON parsing. A tampered manifest, wrong key, missing signature file or malformed signature all surface as `UpdateException`s and nothing is downloaded.
- Android does not show the install confirmation by itself. After `session.commit`, `PackageInstaller` broadcasts `STATUS_PENDING_USER_ACTION` to `ApkInstallReceiver` with the confirmation activity in `Intent.EXTRA_INTENT`; the receiver starts it with `FLAG_ACTIVITY_NEW_TASK`. Without that step the session stays committed and pending forever and no installer screen appears.
- The update endpoint is **not** used on web (`UpdateInstaller.isSupported == false`); the web app is updated by redeploying.
- Patching/GitHub Actions details: [RELEASING.md](RELEASING.md).

## Error handling & edge cases

- Network calls use timeouts (`AppConfig.requestTimeout` = 20 s; feeds 25 s; APK stream 30 s connect / 60 s per chunk).
- Search runs all available sources in parallel; stale responses are dropped by request id; partial failures are reported under the results.
- Home shows per-source failures as a subtle note with pull-to-refresh to retry.
- Browser-local tracks are removed from the library on load because their `blob:` URLs are gone; the count is exposed for diagnostics.
- Podcast feed failures (including browser CORS blocks) show a retry state on the show page.

## Testing

`flutter test` runs 167 unit, widget and integration tests: YouTube fallback (InnerTube search/player parsing, audio-format selection, Invidious fallback, caching, track matching, metadata-preserving fallback), Saavn parsing + YouTube fallbacks (home shelves, search, errors), LRC parsing + active-line lookup, formatters/title clean-up, release-notes formatting for the update dialog, analytics service opt-out/forwarding/persistence with a fake backend, queue ordering (linear, shuffle, repeat, insert/append), source parsers (Radio Browser, iTunes, RSS feed, Subsonic), model JSON round trips, update manifest validation + Ed25519 signature verification + HTTP flows with `MockClient`, `LibraryController` persistence against in-memory sembast, equalizer preset curves + controller + sheet widget tests, download manager tests with a fake file store (progress, errors, retries, cleanup, persistence), real `DownloadFileStore` integration tests against a local HTTP server (chunked streaming, 404/empty/truncated cleanup, delete) and a full download-chain test (controller + store + library persistence + local URI), and widget rendering/tap tests for the shared cards, tiles and empty states plus the search page's "Searching across" source list wrapping long descriptions at narrow phone widths.
