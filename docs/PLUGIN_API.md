# Source plugin API

Lyr's catalogues are plugins. Radio, podcasts, Subsonic and local files are implemented with the same `ContentSource` interface you can use for your own source. Anything you register shows up on **Home** and in **Search**, and its tracks play in the same player and queue as everything else.

## The interface

```dart
// lib/data/sources/content_source.dart
abstract class ContentSource {
  String get id;              // stable, unique, e.g. 'archive' (stored in favourites/playlists)
  String get name;            // shown in the UI
  String get description;     // one-liner for Settings / Search
  IconData get icon;          // icon shown next to content
  bool get isAvailable;       // false hides the source (e.g. not configured)

  Future<List<HomeSection>> homeSections();   // shelves on Home
  Future<List<SearchGroup>> search(String query);
  Future<List<Track>> collectionTracks(MusicCollection collection) async => const []; // albums & playlists

  Future<Track> resolve(Track track) async => track; // refresh expiring URLs before playback
  void dispose() {}
}
```

`HomeSection` and `SearchGroup` both carry `title` plus any of:

- `tracks` — `List<Track>`, playable items shown as cards/rows;
- `shows` — `List<PodcastShow>`, podcast shows (open the built-in show page);
- `collections` — `List<MusicCollection>`, albums or playlists shown as cards with an Album/Playlist badge. Tapping one opens `CollectionPage`, which calls your `collectionTracks(collection)` to load its songs ([MusicCollection] carries your provider `id`, `sourceId`, `kind`, title, subtitle, artwork, year and track count).

**Registration order matters:** sources are shown on Home and in Search in the order they are registered in `bootstrap()` (JioSaavn is first, then local files, Subsonic, radio and podcasts).

`Track` needs:

| Field | Notes |
| --- | --- |
| `id` | Globally unique, e.g. `'archive:item-42'`. Used for likes, history and progress. |
| `title`, `artist`, `album`, `artworkUrl`, `duration` | Display metadata. `artworkUrl` should be an `https://` image. |
| `uri` | A direct audio URL the player can open (or a `file://` URI). |
| `sourceId` | Must equal your source's `id`. |
| `isLive` / `kind` | Use `kind: TrackKind.radio, isLive: true` for endless streams; `kind: TrackKind.episode` gives resume support. |
| `extra` | Arbitrary JSON-safe map for your own data. |

## Example

A complete, compile-ready example lives in [`examples/custom_source.dart`](../examples/custom_source.dart). It returns a few public-domain recordings from the Internet Archive as a Home shelf and searchable tracks.

```dart
class MySource extends ContentSource {
  @override
  String get id => 'my_source';
  @override
  String get name => 'My Source';
  @override
  String get description => 'My own catalogue';
  @override
  IconData get icon => Icons.public_rounded;
  @override
  bool get isAvailable => true;

  final http.Client _client = http.Client();

  @override
  Future<List<HomeSection>> homeSections() async {
    final tracks = await _fetchFeatured();
    return [HomeSection(title: 'Featured on My Source', tracks: tracks)];
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final tracks = await _search(query);
    return [if (tracks.isNotEmpty) SearchGroup(title: 'My Source', tracks: tracks)];
  }

  @override
  void dispose() => _client.close();
}
```

## Registering it

Open `lib/bootstrap.dart` and add one line after the built-in sources:

```dart
final sources = SourceRegistry();
sources.register(radio);
sources.register(podcasts);
sources.register(subsonic);
sources.register(localFiles);

// Your plugin:
sources.register(MySource());
```

That is all: `CatalogController` loads `homeSections()` for every available source on refresh, `SearchPage` queries every available source in parallel, and playback resolves tracks through `SourceRegistry.resolveTrack` → `MySource.resolve`.

## Guidelines

- **Never block on the UI thread.** Do network work inside the async methods; the UI shows loading and error states around them.
- **Throw `SourceException('friendly message')`** for expected failures (bad response, offline, not configured). Other exceptions are shown as a generic error.
- **Keep `id` stable** once users may have liked or favourited your tracks.
- **Expiring URLs:** if stream links expire, return stable `Track.id`s and override `resolve(track)` to return `track.copyWith(uri: freshUrl)`; it is awaited right before loading the track.
- **Web:** requests go straight from the browser, so your backend must send CORS headers (`Access-Control-Allow-Origin`) for search/browse endpoints. Audio playback itself does not need CORS headers.
- **Likes, playlists and history** store the `Track` snapshot as returned, so include everything needed for display and playback in the `Track`.
- **Radio stations** should set `isLive: true` and `kind: TrackKind.radio`; seeking is disabled for them.
- **Podcast-like shows** can return `PodcastShow`s (with an RSS `feedUrl`) in `shows`; the built-in `PodcastShowPage` loads episodes through `PodcastSource.episodesFor`, which only works for feeds fetched by the built-in podcast source. For a custom episode feed, return the episodes as `Track`s with `kind: TrackKind.episode` directly.

## Testing your source

Sources are plain Dart classes. Inject an `http.Client` (or abstract the fetch) and test parsing with `MockClient` from `package:http/testing.dart`, as `test/sources_parsing_test.dart` does for the built-in sources.
