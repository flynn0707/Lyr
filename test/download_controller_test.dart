import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:lyr/data/downloads/download_exception.dart';
import 'package:lyr/data/downloads/download_file_store.dart';
import 'package:lyr/models/track.dart';
import 'package:lyr/state/download_controller.dart';
import 'package:lyr/state/library_controller.dart';

class _FakeDownloadStore extends DownloadFileStore {
  _FakeDownloadStore({this.supported = true});

  final bool supported;
  final Set<String> files = {};
  final List<String> deleted = [];
  final List<Uri> sources = [];
  int saveCalls = 0;
  bool failNext = false;
  Completer<void>? gate;

  @override
  bool get isSupported => supported;

  @override
  Future<({String fileUri, int sizeBytes})> save({
    required String trackId,
    required Uri source,
    required void Function(double progress) onProgress,
  }) async {
    saveCalls++;
    sources.add(source);
    if (gate != null) await gate!.future;
    onProgress(0.5);
    if (failNext) {
      failNext = false;
      throw const DownloadException(
        'The download was interrupted. Check your connection and try again.',
      );
    }
    final uri = 'file:///downloads/${trackId.replaceAll(':', '_')}.mp3';
    files.add(uri);
    onProgress(1.0);
    return (fileUri: uri, sizeBytes: 2048);
  }

  @override
  Future<void> delete(String fileUri) async {
    deleted.add(fileUri);
    files.remove(fileUri);
  }

  @override
  Future<bool> exists(String fileUri) async => files.contains(fileUri);
}

const _episode = Track(
  id: 'podcast:show:ep1',
  title: 'Episode One',
  artist: 'Test Show',
  uri: 'https://cdn.example.com/ep1.mp3',
  sourceId: 'podcasts',
  kind: TrackKind.episode,
);

void main() {
  late Database db;
  late LibraryController library;
  late _FakeDownloadStore store;
  late DownloadController downloads;

  Future<void> setUpController({bool supported = true}) async {
    db = await databaseFactoryMemory
        .openDatabase('downloads_test_${DateTime.now().microsecondsSinceEpoch}.db');
    library = LibraryController(db);
    await library.load();
    store = _FakeDownloadStore(supported: supported);
    downloads = DownloadController(library: library, store: store);
  }

  test('downloads an episode, reports progress and records it in the library', () async {
    await setUpController();
    store.gate = Completer<void>();
    final progressEvents = <double>[];
    downloads.addListener(() {
      if (downloads.isDownloading(_episode.id)) progressEvents.add(downloads.progressFor(_episode.id));
    });

    final future = downloads.download(_episode);
    await Future<void>.delayed(Duration.zero);
    expect(downloads.isDownloading(_episode.id), isTrue);
    expect(downloads.isDownloaded(_episode.id), isFalse);
    expect(downloads.downloads, isEmpty);

    store.gate!.complete();
    expect(await future, isTrue);
    expect(downloads.isDownloading(_episode.id), isFalse);
    expect(downloads.isDownloaded(_episode.id), isTrue);
    expect(downloads.errorFor(_episode.id), isNull);
    expect(progressEvents, contains(0.5));

    final entry = downloads.downloads.single;
    expect(entry.track.id, _episode.id);
    expect(entry.sizeBytes, 2048);
    expect(entry.fileUri, 'file:///downloads/podcast_show_ep1.mp3');
    expect(await downloads.localUriFor(_episode.id), entry.fileUri);
    expect(store.saveCalls, 1);

    // Asking again does nothing while it is already downloaded.
    expect(await downloads.download(_episode), isFalse);
    expect(store.saveCalls, 1);
  });

  test('a failed download records an error, leaves no record and can be retried', () async {
    await setUpController();
    store.failNext = true;
    expect(await downloads.download(_episode), isFalse);
    expect(downloads.isDownloaded(_episode.id), isFalse);
    expect(downloads.isDownloading(_episode.id), isFalse);
    expect(downloads.downloads, isEmpty);
    expect(downloads.errorFor(_episode.id), contains('interrupted'));
    expect(await downloads.localUriFor(_episode.id), isNull);

    expect(await downloads.download(_episode), isTrue);
    expect(downloads.isDownloaded(_episode.id), isTrue);
    expect(downloads.errorFor(_episode.id), isNull);
    expect(downloads.downloads.single.track.id, _episode.id);
  });

  test('unsupported platforms explain that downloads are Android-only', () async {
    await setUpController(supported: false);
    expect(downloads.isSupported, isFalse);
    expect(await downloads.download(_episode), isFalse);
    expect(downloads.errorFor(_episode.id), contains('Android'));
    expect(downloads.downloads, isEmpty);
    expect(store.saveCalls, 0);
    await downloads.cleanupMissingFiles();
  });

  test('rejects live radio and browser-only tracks', () async {
    await setUpController();
    const radio = Track(
      id: 'radio:1',
      title: 'Station',
      uri: 'https://example.com/live',
      sourceId: 'radio',
      isLive: true,
      kind: TrackKind.radio,
    );
    expect(await downloads.download(radio), isFalse);
    expect(downloads.errorFor('radio:1'), contains('cannot be downloaded'));

    const browserFile = Track(
      id: 'local:1',
      title: 'Picked file',
      uri: 'blob:http://localhost/abc',
      sourceId: 'local',
    );
    expect(await downloads.download(browserFile), isFalse);
    expect(downloads.errorFor('local:1'), contains('cannot be downloaded'));
  });

  test('downloads a JioSaavn song directly from its CDN link', () async {
    await setUpController();
    const song = Track(
      id: 'saavn:KGfDrbWe',
      title: 'Kesariya',
      artist: 'Pritam, Arijit Singh',
      album: 'Brahmastra',
      uri: 'https://aac.saavncdn.com/abc_320.mp4',
      sourceId: 'saavn',
      duration: Duration(seconds: 268),
    );
    expect(await downloads.download(song), isTrue);
    expect(downloads.isDownloaded(song.id), isTrue);
    expect(downloads.downloads.single.track.sourceId, 'saavn');
    expect(downloads.downloads.single.track.title, 'Kesariya');
    expect(store.sources, [Uri.parse('https://aac.saavncdn.com/abc_320.mp4')]);
    expect(await downloads.localUriFor(song.id), isNotNull);
  });

  test('resolves a lazy YouTube song to a stream URL before downloading it', () async {
    await setUpController();
    final requested = <Track>[];
    final resolved = DownloadController(
      library: library,
      store: store,
      streamResolver: (track) async {
        requested.add(track);
        return Uri.parse('https://rr1.googlevideo.test/audio_140.mp4');
      },
    );
    const song = Track(
      id: 'youtube:BddP6PYo2gs',
      title: 'Kesariya',
      artist: 'Arijit Singh',
      uri: 'youtube://BddP6PYo2gs',
      sourceId: 'youtube',
      duration: Duration(seconds: 268),
    );
    expect(await resolved.download(song), isTrue);
    expect(requested.single.id, song.id);
    expect(store.sources, [Uri.parse('https://rr1.googlevideo.test/audio_140.mp4')]);
    final entry = resolved.downloads.single;
    // The saved snapshot keeps the lazy YouTube URI so playback can re-resolve
    // a fresh stream if the download is ever removed.
    expect(entry.track.uri, 'youtube://BddP6PYo2gs');
    expect(entry.track.sourceId, 'youtube');
    expect(resolved.isDownloaded(song.id), isTrue);
    expect(await resolved.localUriFor(song.id), entry.fileUri);
  });

  test('a YouTube song fails cleanly when no audio stream can be resolved', () async {
    await setUpController();
    final resolved = DownloadController(
      library: library,
      store: store,
      streamResolver: (_) async => null,
    );
    const song = Track(
      id: 'youtube:BddP6PYo2gs',
      title: 'Kesariya',
      uri: 'youtube://BddP6PYo2gs',
      sourceId: 'youtube',
    );
    expect(await resolved.download(song), isFalse);
    expect(resolved.isDownloading(song.id), isFalse);
    expect(resolved.isDownloaded(song.id), isFalse);
    expect(resolved.errorFor(song.id), contains('YouTube audio stream'));
    expect(store.saveCalls, 0);
    expect(store.sources, isEmpty);
  });

  test('a non-HTTP placeholder without a resolver is rejected', () async {
    await setUpController();
    const track = Track(id: 'plugin:abc', title: 'Mystery', uri: 'plugin://abc', sourceId: 'plugin');
    expect(await downloads.download(track), isFalse);
    expect(downloads.errorFor('plugin:abc'), contains('cannot be downloaded'));
    expect(store.saveCalls, 0);
  });

  test('removing a download deletes the record and the file', () async {
    await setUpController();
    expect(await downloads.download(_episode), isTrue);
    final fileUri = downloads.downloads.single.fileUri;

    await downloads.removeDownload(_episode.id);
    expect(downloads.isDownloaded(_episode.id), isFalse);
    expect(downloads.downloads, isEmpty);
    expect(store.deleted, [fileUri]);
    expect(store.files, isEmpty);
    expect(await downloads.localUriFor(_episode.id), isNull);
  });

  test('missing files are ignored for playback and cleaned up', () async {
    await setUpController();
    expect(await downloads.download(_episode), isTrue);
    // Simulate the file vanishing from storage.
    store.files.clear();

    expect(await downloads.localUriFor(_episode.id), isNull);
    expect(downloads.isDownloaded(_episode.id), isTrue);

    await downloads.cleanupMissingFiles();
    expect(downloads.isDownloaded(_episode.id), isFalse);
    expect(downloads.downloads, isEmpty);
  });

  test('download records are persisted in the library database', () async {
    await setUpController();
    expect(await downloads.download(_episode), isTrue);
    final second = LibraryController(db);
    await second.load();
    final entry = second.downloads.single;
    expect(entry.track.id, _episode.id);
    expect(entry.track.title, 'Episode One');
    expect(entry.fileUri, 'file:///downloads/podcast_show_ep1.mp3');
    expect(entry.sizeBytes, 2048);
  });
}
