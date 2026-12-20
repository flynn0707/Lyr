import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:lyr/models/podcast_show.dart';
import 'package:lyr/models/track.dart';
import 'package:lyr/state/library_controller.dart';

Track song(String id) => Track(
      id: id,
      title: 'Title $id',
      artist: 'Artist',
      uri: 'https://example.com/$id.mp3',
      sourceId: 'radio',
    );

void main() {
  late Database db;
  late LibraryController controller;

  setUp(() async {
    db = await databaseFactoryMemory
        .openDatabase('library_test_${DateTime.now().microsecondsSinceEpoch}.db');
    controller = LibraryController(db);
    await controller.load();
  });

  test('starts empty and loaded', () {
    expect(controller.isLoaded, isTrue);
    expect(controller.likedTracks, isEmpty);
    expect(controller.playlists, isEmpty);
    expect(controller.history, isEmpty);
    expect(controller.localTracks, isEmpty);
    expect(controller.radioFavorites, isEmpty);
    expect(controller.podcastSubscriptions, isEmpty);
  });

  test('toggleLike adds newest first and removes again', () async {
    expect(await controller.toggleLike(song('a')), isTrue);
    expect(await controller.toggleLike(song('b')), isTrue);
    expect(controller.isLiked('a'), isTrue);
    expect(controller.likedTracks.map((t) => t.id).toList(), ['b', 'a']);

    expect(await controller.toggleLike(song('a')), isFalse);
    expect(controller.isLiked('a'), isFalse);
    expect(controller.likedTracks.map((t) => t.id).toList(), ['b']);
  });

  test('playlist create, rename, add, remove and delete', () async {
    final playlist = await controller.createPlaylist('  Road trip  ');
    expect(playlist.name, 'Road trip');
    expect(controller.playlists.length, 1);

    expect(await controller.addTrackToPlaylist(playlist.id, song('a')), isTrue);
    expect(await controller.addTrackToPlaylist(playlist.id, song('a')), isFalse);
    expect(await controller.addTrackToPlaylist(playlist.id, song('b')), isTrue);
    expect(controller.playlistById(playlist.id)!.tracks.length, 2);

    await controller.renamePlaylist(playlist.id, 'Highway');
    expect(controller.playlistById(playlist.id)!.name, 'Highway');

    await controller.removeTrackFromPlaylist(playlist.id, 'a');
    expect(controller.playlistById(playlist.id)!.tracks.single.id, 'b');

    await controller.deletePlaylist(playlist.id);
    expect(controller.playlistById(playlist.id), isNull);
    expect(controller.playlists, isEmpty);
  });

  test('local tracks add and remove', () async {
    final local = Track(id: 'local:1', title: 'Mine', uri: 'file:///music/a.mp3', sourceId: 'local');
    await controller.addLocalTracks([local]);
    expect(controller.localTracks.single.id, 'local:1');
    await controller.addLocalTracks([local]);
    expect(controller.localTracks.length, 1);
    await controller.removeLocalTrack('local:1');
    expect(controller.localTracks, isEmpty);
  });

  test('radio favourites and podcast subscriptions toggle', () async {
    final station = Track(
      id: 'radio:1',
      title: 'Station',
      uri: 'https://example.com/live',
      sourceId: 'radio',
      kind: TrackKind.radio,
      isLive: true,
    );
    expect(await controller.toggleRadioFavorite(station), isTrue);
    expect(controller.isRadioFavorite('radio:1'), isTrue);
    expect(await controller.toggleRadioFavorite(station), isFalse);
    expect(controller.radioFavorites, isEmpty);

    const show = PodcastShow(id: 'itunes:1', title: 'Show', feedUrl: 'https://example.com/rss');
    expect(await controller.togglePodcastSubscription(show), isTrue);
    expect(controller.isPodcastSubscribed('itunes:1'), isTrue);
    expect(await controller.togglePodcastSubscription(show), isFalse);
    expect(controller.podcastSubscriptions, isEmpty);
  });

  test('history keeps newest first and moves replays to the top', () async {
    await controller.recordPlay(song('a'));
    await controller.recordPlay(song('b'));
    await controller.recordPlay(song('c'));
    expect(controller.history.map((e) => e.track.id).toList(), ['c', 'b', 'a']);

    await controller.recordPlay(song('a'));
    expect(controller.history.map((e) => e.track.id).toList(), ['a', 'c', 'b']);

    await controller.clearHistory();
    expect(controller.history, isEmpty);
  });

  test('episode progress saves and clears', () async {
    await controller.saveEpisodeProgress('ep:1', const Duration(seconds: 70), const Duration(seconds: 100));
    final progress = controller.episodeProgress('ep:1');
    expect(progress, isNotNull);
    expect(progress!.position, const Duration(seconds: 70));
    expect(progress.duration, const Duration(seconds: 100));

    await controller.clearEpisodeProgress('ep:1');
    expect(controller.episodeProgress('ep:1'), isNull);
  });

  test('a second controller reads back everything from the same database', () async {
    await controller.toggleLike(song('a'));
    final playlist = await controller.createPlaylist('Mixed');
    await controller.addTrackToPlaylist(playlist.id, song('b'));
    await controller.recordPlay(song('c'));
    await controller.saveEpisodeProgress('ep:1', const Duration(seconds: 30), null);
    const show = PodcastShow(id: 'itunes:2', title: 'Show', feedUrl: 'https://example.com/rss');
    await controller.togglePodcastSubscription(show);

    final second = LibraryController(db);
    await second.load();
    expect(second.isLiked('a'), isTrue);
    expect(second.playlists.single.name, 'Mixed');
    expect(second.playlists.single.tracks.single.id, 'b');
    expect(second.history.single.track.id, 'c');
    expect(second.episodeProgress('ep:1')!.position, const Duration(seconds: 30));
    expect(second.podcastSubscriptions.single.id, 'itunes:2');
  });
}
