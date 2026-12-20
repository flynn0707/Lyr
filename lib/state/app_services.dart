import 'package:shared_preferences/shared_preferences.dart';

import '../data/analytics/analytics_service.dart';
import '../data/services/lyrics_service.dart';
import '../data/services/youtube_audio_service.dart';
import '../data/sources/local_files_source.dart';
import '../data/sources/podcast_source.dart';
import '../data/sources/radio_browser_source.dart';
import '../data/sources/saavn_source.dart';
import '../data/sources/source_registry.dart';
import '../data/sources/subsonic_source.dart';
import '../playback/playback_controller.dart';
import 'catalog_controller.dart';
import 'download_controller.dart';
import 'equalizer_controller.dart';
import 'library_controller.dart';
import 'settings_controller.dart';
import 'update_controller.dart';

/// Everything long-lived that the widget tree needs, created once at startup.
class AppServices {
  AppServices({
    required this.prefs,
    required this.settings,
    required this.library,
    required this.sources,
    required this.saavn,
    required this.radio,
    required this.podcasts,
    required this.subsonic,
    required this.localFiles,
    required this.playback,
    required this.catalog,
    required this.lyrics,
    required this.updates,
    required this.equalizer,
    required this.downloads,
    required this.youtube,
    required this.analytics,
  });

  final SharedPreferences prefs;
  final SettingsController settings;
  final LibraryController library;
  final SourceRegistry sources;
  final SaavnSource saavn;
  final RadioBrowserSource radio;
  final PodcastSource podcasts;
  final SubsonicSource subsonic;
  final LocalFilesSource localFiles;
  final PlaybackController playback;
  final CatalogController catalog;
  final LyricsService lyrics;
  final UpdateController updates;
  final EqualizerController equalizer;
  final DownloadController downloads;
  final YouTubeAudioService youtube;
  final AnalyticsService analytics;

  /// Opens the file picker, stores the chosen audio files and adds them to
  /// the library. Returns how many files were added.
  Future<int> importLocalFiles() async {
    final tracks = await localFiles.pickAudioFiles();
    if (tracks.isEmpty) return 0;
    await library.addLocalTracks(tracks);
    await catalog.refresh();
    return tracks.length;
  }

  void dispose() {
    playback.dispose();
    updates.dispose();
    equalizer.dispose();
    downloads.dispose();
    lyrics.dispose();
    library.dispose();
    sources.disposeAll();
    youtube.dispose();
  }
}
