import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/models/playlist.dart';
import 'package:lyr/models/podcast_show.dart';
import 'package:lyr/models/track.dart';
import 'package:lyr/models/update_info.dart';

void main() {
  group('Track', () {
    const track = Track(
      id: 'local:1',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      artworkUrl: 'https://example.com/art.jpg',
      uri: 'https://example.com/song.mp3',
      sourceId: 'local',
      duration: Duration(minutes: 3, seconds: 20),
      extra: {'fileName': 'song.mp3', 'bitrate': 320},
    );

    test('survives a JSON round trip', () {
      final restored = Track.fromJson(track.toJson());
      expect(restored.id, track.id);
      expect(restored.title, track.title);
      expect(restored.artist, track.artist);
      expect(restored.album, track.album);
      expect(restored.artworkUrl, track.artworkUrl);
      expect(restored.uri, track.uri);
      expect(restored.sourceId, track.sourceId);
      expect(restored.duration, track.duration);
      expect(restored.isLive, isFalse);
      expect(restored.kind, TrackKind.song);
      expect(restored.extra['bitrate'], 320);
    });

    test('converts to a media item for the system UI', () {
      final item = track.toMediaItem();
      expect(item.id, track.id);
      expect(item.title, track.title);
      expect(item.artist, track.artist);
      expect(item.album, track.album);
      expect(item.artUri, Uri.parse(track.artworkUrl!));
      expect(item.duration, track.duration);
    });

    test('live radio has no media duration and a subtitle with its artist', () {
      const radio = Track(
        id: 'radio:1',
        title: 'Station',
        artist: 'Live radio · India',
        uri: 'https://example.com/stream',
        sourceId: 'radio',
        isLive: true,
        kind: TrackKind.radio,
      );
      final item = radio.toMediaItem();
      expect(item.isLive, isTrue);
      expect(item.duration, isNull);
      expect(radio.subtitle, 'Live radio · India');
      expect(radio.isRadio, isTrue);
    });

    test('equality is based on id', () {
      const copy = Track(id: 'local:1', title: 'Other', uri: 'x', sourceId: 'local');
      expect(copy, track);
    });
  });

  test('Playlist survives a JSON round trip', () {
    final now = DateTime(2026, 1, 2, 3, 4, 5);
    final playlist = Playlist(
      id: 'pl:1',
      name: 'Road trip',
      tracks: const [Track(id: 'a', title: 'A', uri: 'x', sourceId: 'radio')],
      createdAt: now,
      updatedAt: now,
    );
    final restored = Playlist.fromJson(playlist.toJson());
    expect(restored.id, playlist.id);
    expect(restored.name, playlist.name);
    expect(restored.tracks.single.id, 'a');
    expect(restored.createdAt, now);
  });

  test('PodcastShow survives a JSON round trip', () {
    const show = PodcastShow(
      id: 'itunes:5',
      title: 'Show',
      publisher: 'Pub',
      artworkUrl: 'https://example.com/a.jpg',
      feedUrl: 'https://example.com/rss',
      genre: 'News',
      episodeCount: 10,
    );
    final restored = PodcastShow.fromJson(show.toJson());
    expect(restored, show);
    expect(restored.title, 'Show');
    expect(restored.episodeCount, 10);
  });

  group('UpdateInfo', () {
    final json = {
      'schema': 1,
      'versionName': '1.2.0',
      'versionCode': 3,
      'publishedAt': '2026-12-19T10:00:00Z',
      'releaseNotes': 'New things',
      'releaseUrl': 'https://example.com/release',
      'assets': [
        {
          'abi': 'arm64-v8a',
          'url': 'https://example.com/app-arm64.apk',
          'size': 1000,
          'sha256': 'a' * 64,
        },
        {
          'abi': 'universal',
          'url': 'https://example.com/app-universal.apk',
          'size': 2000,
          'sha256': 'b' * 64,
        },
      ],
    };

    test('parses and picks a matching asset, falling back to universal', () {
      final info = UpdateInfo.fromJson(json);
      expect(info.versionName, '1.2.0');
      expect(info.versionCode, 3);
      expect(info.assets.length, 2);
      expect(info.pickAssetFor(['arm64-v8a'])!.abi, 'arm64-v8a');
      expect(info.pickAssetFor(['x86_64'])!.abi, 'universal');
      expect(info.pickAssetFor(['x86_64', 'arm64-v8a'])!.abi, 'arm64-v8a');
    });

    test('returns null when no asset fits', () {
      final info = UpdateInfo.fromJson({...json, 'assets': [(json['assets']! as List).first]});
      expect(info.pickAssetFor(['x86_64']), isNull);
    });

    test('rejects invalid manifests and assets', () {
      expect(() => UpdateInfo.fromJson({...json, 'schema': 2}), throwsFormatException);
      expect(() => UpdateInfo.fromJson({...json, 'versionCode': 0}), throwsFormatException);
      expect(() => UpdateInfo.fromJson({...json, 'assets': []}), throwsFormatException);
      expect(
        () => UpdateInfo.fromJson({
          ...json,
          'assets': [
            {'abi': 'universal', 'url': 'http://insecure.example.com/app.apk', 'size': 1, 'sha256': 'a' * 64},
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => UpdateInfo.fromJson({
          ...json,
          'assets': [
            {'abi': 'universal', 'url': 'https://example.com/app.apk', 'size': 1, 'sha256': 'not-a-hash'},
          ],
        }),
        throwsFormatException,
      );
    });
  });
}
