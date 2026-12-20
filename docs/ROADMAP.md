# Roadmap & feature map

Lyr 1.0 is a complete, usable player, but "every feature of a mature open-source player" is a multi-phase effort. This page maps the big feature areas to their status so you can plan the next phases. Statuses: **Done** (in 1.0), **Next** (planned, builds on 1.0), **Later**, **Not planned** (deliberately excluded).

## Listening & playback

| Feature | Status | Notes |
| --- | --- | --- |
| Songs, albums, charts & playlists on Home (JioSaavn) | Done | Home modules + hydrated Trending songs + Top hits / Bollywood / Punjabi / Lo-fi / English shelves; Top charts, New albums and Playlists collections with album/playlist pages; song + album search; 320 kbps AAC streams via community JioSaavn mirrors with a fallback mirror. Registered first on Home and Search. |
| Local file playback | Done | Files copied into app storage on Android; session-only in browser. |
| Background playback + media notification + lock screen + headset buttons (Android) | Done | `audio_service` + `just_audio`, `AudioServiceActivity`. |
| Queue, play next, add to queue, shuffle, repeat off/all/one | Done | Pure `PlayOrder` logic with tests. |
| Seek, playback speed, sleep timer (timed / end of track) | Done | |
| Resume last session (queue + position, paused) | Done | Toggle in Settings → Playback. |
| Live internet radio (browse/search/favourites) | Done | Radio Browser directory. |
| Podcasts: search, subscribe, stream episodes, resume, played marks | Done | Apple directory + RSS. |
| Own music server (Subsonic-compatible) | Done | Token auth, random/starred/search. |
| Synced lyrics with auto-scroll + tap-to-seek, plain lyrics | Done | LRCLIB; line-level LRC parser supporting word-tag stripping. |
| Gapless playback / crossfade | Next | Needs dual-player crossfade engine. |
| System equalizer with presets + per-band sliders (Android) | Done | Uses the device's built-in equalizer via `just_audio` `AndroidEqualizer`; settings persisted. |
| Fixed 10–15 band equalizer with bass boost / virtualizer (Android) | Next | Needs a custom audio processor instead of the system equalizer. |
| Offline downloads for songs & podcast episodes (Android) | Done | Songs from JioSaavn (direct 320 kbps AAC) and the YouTube fallback (audio stream resolved first), plus podcast episodes; stored in app storage, played from the local file, managed in Library → Downloads. |
| Web offline downloads (IndexedDB/Cache Storage) | Later | Native downloads are Android-only; browser storage quotas make this a separate design. |
| Word-by-word karaoke highlighting | Next | Parser keeps word timings; renderer animates per word. |
| Multiple lyric providers + per-song offset/size settings | Next | Additional providers behind a `LyricsProvider` interface. |
| Sleep timer fade-out, volume normalisation | Later | |
| Sound tools: bass boost, stereo widening, AutoEq profiles | Later | |
| Casting (Chromecast/DLNA), Listen Together rooms, song recognition, 3D/8D remix | Later | Each is a large standalone subsystem. |

## Library & account

| Feature | Status | Notes |
| --- | --- | --- |
| Liked songs, playlists, history, radio favourites, podcast subscriptions | Done | In local sembast DB. |
| Smart playlists (rule-based) | Next | Query layer over history/likes/local metadata. |
| Listening stats ("Replay", yearly wrap-up) | Next | Aggregations over `history`. |
| Import/export library & settings as JSON | Next | Serialise the sembast stores + preferences. |
| Playlist import from other services (CSV / links) | Later | Needs matching service. |
| Subsonic browsing by album/artist, not just songs | Next | Extend `SubsonicSource` with album/artist pages. |
| New-release alerts, explicit-content filters, ringtone setting | Later | |
| Last.fm / ListenBrainz scrobbling, Spotify library sync | Later | Requires user API keys / OAuth. |
| YouTube audio fallback when JioSaavn fails (Home, Search, playback) | Done | InnerTube (`ANDROID_VR` audio streams, `WEB` search) on Android + CORS-enabled Invidious instances on web; Saavn→YouTube track matching keeps the original metadata; labelled "· YouTube" where shelves/results come from YouTube. |
| YouTube Music lossless add-ons / full YouTube Music UI | Not planned | Lossless audio is not available from YouTube; JioSaavn covers songs and albums on Home. Use the plugin API if you accept the risk yourself. |

## Platforms

| Platform | Status | Notes |
| --- | --- | --- |
| Android phone/tablet | Done | Background playback + signed in-app updates. |
| Web | Done | Responsive layout, IndexedDB library, same sources. |
| Android Auto / Android TV / Wear OS | Later | Each is a separate surface over the same services. |
| Windows / macOS / Linux | Next | Add desktop platform folders; player core is already platform-neutral (desktop audio plugin needed). |
| iOS | Later | Add iOS platform; background audio needs Xcode on macOS. |
| Home-screen widgets | Later | |

## Look & feel

| Feature | Status | Notes |
| --- | --- | --- |
| Material 3 light/dark/pure black, 6 accents, responsive nav | Done | |
| Cover-derived dynamic colours, glass/blur surfaces, animated transitions | Next | `palette_generator` + `BackdropFilter`; optional motion settings. |
| Multiple player layouts (vinyl, cassette, minimal, lyrics-first, ...) | Next | Player is a single page today; layouts can be selectable widgets. |
| Localisation | Next | Extract strings to ARB files with `flutter_localizations`. |
| Custom app icon & splash | Next | Placeholder Flutter icon in 1.0. |

## Distribution

| Feature | Status | Notes |
| --- | --- | --- |
| CI: analyze, tests, web + debug APK, tooling smoke test | Done | `.github/workflows/ci.yml`. |
| Tag-driven signed releases (per-ABI + universal APKs, web zip, SHA-256 sums) | Done | `.github/workflows/release.yml`. |
| Signed update manifest (Ed25519) + in-app download/verify/install | Done | `UpdateService`, `UpdateController`, Kotlin `PackageInstaller` channel. |
| Web auto-deploy to GitHub Pages | Done (opt-in) | `.github/workflows/pages.yml`. |
| Desktop auto-update | Later | Reuse the signed manifest pattern with platform installers. |
| Store listings (Play/F-Droid metadata) | Later | |
