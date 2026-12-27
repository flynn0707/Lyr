/// Static configuration for the app.
///
/// Values that differ between builds (the update endpoint) can be overridden
/// at build time with `--dart-define`, for example:
///
///   flutter build apk --dart-define=UPDATE_MANIFEST_URL=https://github.com/me/lyr/releases/latest/download/update-manifest.json
class AppConfig {
  AppConfig._();

  static const String appName = 'Lyr';
  static const String appSlug = 'lyr';
  static const String tagline = 'Your music, from sources you choose.';
  static const String androidPackage = 'app.lyr.player';

  // ---- Updates -------------------------------------------------------------
  // The signed update manifest published with every GitHub Release of this
  // repository. Release workflow builds pass UPDATE_MANIFEST_URL explicitly;
  // the default keeps locally built release APKs on the same update channel.
  static const String defaultUpdateManifestUrl =
      'https://github.com/flynn0707/Lyr/releases/latest/download/update-manifest.json';
  static const String updateManifestUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_URL',
    defaultValue: defaultUpdateManifestUrl,
  );

  /// Ed25519 public key (base64, raw 32 bytes) used to verify the manifest.
  /// Regenerate with `node tool/update_keys.mjs` and replace this value.
  static const String updatePublicKey = String.fromEnvironment(
    'UPDATE_PUBLIC_KEY',
    defaultValue: 'pEDWODcckW/pn/DeBVWOl+4gTfY57bBe9/Wq+TG5ep8=',
  );

  static bool get updatesConfigured => !updateManifestUrl.contains('OWNER/REPO');

  // ---- Public, key-free services ------------------------------------------
  static const String radioApiBase = 'https://de1.api.radio-browser.info';
  static const String lyricsApiBase = 'https://lrclib.net';
  static const String itunesApiBase = 'https://itunes.apple.com';

  // ---- JioSaavn music (community REST mirrors, CORS enabled) ---------------
  // The primary mirror serves home modules, search, albums and playlists. The
  // fallback mirror is used when the primary is down and can refresh stream
  // URLs by song id. Override either with:
  //   --dart-define=SAAVN_API_BASE=https://your-mirror.example
  //   --dart-define=SAAVN_FALLBACK_API_BASE=https://your-mirror.example
  static const String saavnApiBase = String.fromEnvironment(
    'SAAVN_API_BASE',
    defaultValue: 'https://jiosaavn-api-privatecvc2.vercel.app',
  );
  static const String saavnFallbackApiBase = String.fromEnvironment(
    'SAAVN_FALLBACK_API_BASE',
    defaultValue: 'https://saavn.sumit.co/api',
  );

  /// Extra community mirrors (saavn.dev-compatible API shape with CORS
  /// enabled). The primary and fallback mirrors above can go offline or hit
  /// their hosting limits; these are tried next so search, albums, playlists
  /// and stream-url refreshes keep working. They serve the same endpoints
  /// under `/api`, so each base already includes that suffix.
  static const List<String> saavnExtraApiBases = [
    'https://saavn-api.itz-anya.workers.dev/api',
    'https://jiosaavn-api-cyan-theta.vercel.app/api',
    'https://jiosaavnsearch-up.vercel.app/api',
  ];

  // ---- YouTube audio fallback --------------------------------------------
  // Used when JioSaavn fails (playback, home shelves or search). Android talks
  // to YouTube's InnerTube endpoints directly; the web uses Invidious public
  // API instances (they send CORS headers). Override the first instance with:
  //   --dart-define=INVIDIOUS_API_BASE=https://your-invidious.example
  static const String invidiousApiBase = String.fromEnvironment(
    'INVIDIOUS_API_BASE',
    defaultValue: 'https://yt.chocolatemoo53.com',
  );
  static const List<String> invidiousFallbackBases = [
    'https://invidious.private.coffee',
    'https://iv.datura.network',
  ];

  /// Languages requested for the Home modules (comma separated).
  static const String saavnLanguages = 'hindi,english,punjabi,tamil,telugu';

  // ---- Behaviour -----------------------------------------------------------
  static const Duration updateCheckInterval = Duration(hours: 24);
  static const Duration requestTimeout = Duration(seconds: 20);
  static const int maxHistoryEntries = 300;
  static const List<double> speedOptions = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
}
