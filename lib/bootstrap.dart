import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_config.dart';
import 'data/analytics/analytics_service.dart';
import 'data/services/lyrics_service.dart';
import 'data/services/youtube_audio_service.dart';
import 'data/sources/local_files_source.dart';
import 'data/sources/podcast_source.dart';
import 'data/sources/radio_browser_source.dart';
import 'data/sources/saavn_source.dart';
import 'data/sources/source_registry.dart';
import 'data/sources/subsonic_source.dart';
import 'data/storage/app_database.dart';
import 'data/update/update_installer.dart';
import 'data/update/update_service.dart';
import 'playback/equalizer_support.dart';
import 'playback/music_audio_handler.dart';
import 'playback/playback_controller.dart';
import 'state/app_services.dart';
import 'state/catalog_controller.dart';
import 'state/download_controller.dart';
import 'state/equalizer_controller.dart';
import 'state/library_controller.dart';
import 'state/settings_controller.dart';
import 'state/update_controller.dart';

/// Creates and wires every long-lived service. Call after
/// `WidgetsFlutterBinding.ensureInitialized()`.
Future<AppServices> bootstrap() async {
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs);
  // Google Analytics for Firebase. On by default; users can opt out in
  // Settings. Falls back to a no-op service when Firebase is not configured.
  final analytics = await AnalyticsService.create(enabled: settings.analyticsEnabled);

  final database = await openAppDatabase();
  final library = LibraryController(database);
  await library.load();

  // ---- Content sources (built-in). Register plugins below. ----------------
  final sources = SourceRegistry();
  // YouTube audio fallback: used when JioSaavn fails (home, search, playback).
  final youtube = YouTubeAudioService();
  final saavn = SaavnSource(youtube: youtube);
  final radio = RadioBrowserSource();
  final podcasts = PodcastSource();
  final subsonic = SubsonicSource(() => settings.subsonic);
  final localFiles = LocalFilesSource(() => library.localTracks);
  // Registration order is also the order on Home and in Search: music first.
  sources.register(saavn);
  sources.register(localFiles);
  sources.register(subsonic);
  sources.register(radio);
  sources.register(podcasts);

  // ---- Plugin API: add your own source here, for example:
  // sources.register(MyCustomSource());

  // ---- Playback -----------------------------------------------------------
  // The equalizer must be created before the player so its audio pipeline can
  // be attached. It is a no-op on the web.
  final equalizer = EqualizerController(support: EqualizerSupport(), prefs: prefs);
  final MusicAudioHandler handler;
  if (kIsWeb) {
    // On the web the handler is a plain object; the browser plays audio
    // through just_audio's HTML audio element.
    handler = MusicAudioHandler();
  } else {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    handler = await AudioService.init<MusicAudioHandler>(
      builder: () => MusicAudioHandler(audioPipeline: equalizer.createPipeline()),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'app.lyr.player.playback',
        androidNotificationChannelName: 'Playback',
        androidNotificationChannelDescription: 'Music, radio and podcast controls',
        androidNotificationIcon: 'mipmap/ic_launcher',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
        fastForwardInterval: Duration(seconds: 15),
        rewindInterval: Duration(seconds: 10),
      ),
    );
  }
  // Offline downloads (songs and episodes saved in app storage; unsupported
  // on web). Lazy `youtube://` tracks are resolved to a real audio stream
  // before the download starts.
  final downloads = DownloadController(
    library: library,
    analytics: analytics,
    streamResolver: (track) async {
      if (track.sourceId == 'youtube') {
        final resolved = await youtube.resolveTrack(track);
        if (resolved != null) return Uri.tryParse(resolved.uri);
      }
      return null;
    },
  );
  unawaited(downloads.cleanupMissingFiles());

  // Downloaded tracks play from their local file; everything else is resolved
  // through its source (refreshing expiring URLs).
  handler.trackResolver = (track) async {
    final localUri = await downloads.localUriFor(track.id);
    if (localUri != null) {
      // Keep the network URL alongside the local file: if the download is
      // later removed, saved queues/likes/history can fall back to streaming.
      return track.copyWith(
        uri: localUri,
        extra: {
          if (!track.uri.startsWith('file:')) 'remoteUri': track.uri,
          ...track.extra,
        },
      );
    }
    // A saved track still pointing at a deleted download: go back to its
    // original URL (which may itself be a lazy youtube:// placeholder).
    var effective = track;
    final remoteUri = track.extra['remoteUri'];
    if (track.uri.startsWith('file:') && remoteUri is String && remoteUri.isNotEmpty) {
      effective = track.copyWith(
        uri: remoteUri,
        extra: Map<String, dynamic>.of(track.extra)..remove('remoteUri'),
      );
    }
    if (effective.sourceId == 'youtube') {
      final resolved = await youtube.resolveTrack(effective);
      if (resolved != null) return resolved;
      throw const YouTubeException('YouTube audio is unavailable for this track right now.');
    }
    return sources.resolveTrack(effective);
  };
  // If a JioSaavn track fails to play, swap in the same song from YouTube.
  handler.fallbackResolver = (track) => youtube.fallbackForTrack(track);
  // Resolves once the player is active on Android; a no-op on the web.
  unawaited(equalizer.init());

  final playback = PlaybackController(
    handler: handler,
    library: library,
    prefs: prefs,
    persistSession: settings.persistSession,
    analytics: analytics,
  );

  final catalog = CatalogController(sources);
  final lyrics = LyricsService();

  // ---- Updates ------------------------------------------------------------
  var versionCode = 0;
  var versionName = '1.0.0';
  try {
    final info = await PackageInfo.fromPlatform();
    versionName = info.version;
    versionCode = int.tryParse(info.buildNumber) ?? 0;
  } catch (_) {
    // Keep defaults when platform info is unavailable (for example in tests).
  }
  final updates = UpdateController(
    service: UpdateService(),
    installer: UpdateInstaller(),
    settings: settings,
    currentVersionCode: versionCode,
    currentVersionName: versionName,
    updatesConfigured: AppConfig.updatesConfigured,
    analytics: analytics,
  );

  analytics.logEvent('app_start', {
    'version': versionName,
    'build': versionCode,
    'platform': kIsWeb ? 'web' : 'android',
  });

  // Silent check: respects the once-a-day interval and is a no-op on web.
  unawaited(updates.checkForUpdates());

  return AppServices(
    prefs: prefs,
    settings: settings,
    library: library,
    sources: sources,
    saavn: saavn,
    radio: radio,
    podcasts: podcasts,
    subsonic: subsonic,
    localFiles: localFiles,
    playback: playback,
    catalog: catalog,
    lyrics: lyrics,
    updates: updates,
    equalizer: equalizer,
    downloads: downloads,
    youtube: youtube,
    analytics: analytics,
  );
}
