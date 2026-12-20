import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/data/sources/podcast_source.dart';
import 'package:lyr/data/sources/radio_browser_source.dart';
import 'package:lyr/data/sources/subsonic_source.dart';
import 'package:lyr/models/podcast_show.dart';
import 'package:lyr/models/subsonic_config.dart';
import 'package:lyr/models/track.dart';

void main() {
  group('RadioBrowserSource.trackFromStation', () {
    test('maps a station into a live radio track', () {
      final track = RadioBrowserSource.trackFromStation({
        'stationuuid': 'abc-123',
        'name': 'Smooth Jazz Radio',
        'url_resolved': 'https://stream.example.com/jazz',
        'favicon': 'https://example.com/logo.png',
        'country': 'India',
        'tags': 'jazz,smooth,lounge,extra,toolong',
        'codec': 'MP3',
        'bitrate': 128,
        'homepage': 'https://example.com',
      });
      expect(track, isNotNull);
      expect(track!.id, 'radio:abc-123');
      expect(track.title, 'Smooth Jazz Radio');
      expect(track.uri, 'https://stream.example.com/jazz');
      expect(track.isLive, isTrue);
      expect(track.kind, TrackKind.radio);
      expect(track.artworkUrl, 'https://example.com/logo.png');
      expect(track.artist, contains('India'));
      expect(track.artist, contains('128 kbps'));
      expect(track.description, 'jazz, smooth, lounge, extra');
      expect(track.sourceId, 'radio');
    });

    test('falls back to url and ignores non-http favicons', () {
      final track = RadioBrowserSource.trackFromStation({
        'stationuuid': 'x',
        'name': 'Station',
        'url': 'http://stream.example.com/live',
        'favicon': '',
      });
      expect(track, isNotNull);
      expect(track!.uri, 'http://stream.example.com/live');
      expect(track.artworkUrl, isNull);
      expect(track.artist, 'Live radio');
    });

    test('returns null without a stream url or name', () {
      expect(RadioBrowserSource.trackFromStation({'stationuuid': 'a', 'name': 'No URL'}), isNull);
      expect(RadioBrowserSource.trackFromStation({'stationuuid': 'a', 'url': 'http://x'}), isNull);
      expect(RadioBrowserSource.trackFromStation({'name': 'No id', 'url': 'http://x'}), isNull);
    });
  });

  group('PodcastSource', () {
    const sampleFeed = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Test Show</title>
    <itunes:image href="https://example.com/show.jpg"/>
    <item>
      <title>Episode One</title>
      <guid>ep-1</guid>
      <enclosure url="https://cdn.example.com/ep1.mp3" type="audio/mpeg" length="123"/>
      <itunes:duration>01:02:03</itunes:duration>
      <description>&lt;p&gt;First &amp;amp; best episode.&lt;/p&gt;</description>
    </item>
    <item>
      <title>Episode Two</title>
      <guid>ep-2</guid>
      <enclosure url="https://cdn.example.com/ep2.mp3" type="audio/mpeg"/>
      <itunes:duration>754</itunes:duration>
      <itunes:image href="https://example.com/ep2.jpg"/>
    </item>
    <item>
      <title>No audio here</title>
    </item>
    <item>
      <title>Episode Four</title>
      <guid>ep-4</guid>
      <media:content xmlns:media="http://search.yahoo.com/mrss/" url="https://cdn.example.com/ep4.mp3" type="audio/mpeg"/>
    </item>
  </channel>
</rss>''';

    const show = PodcastShow(
      id: 'itunes:1',
      title: 'Fallback title',
      publisher: 'Test Publisher',
      artworkUrl: 'https://example.com/fallback.jpg',
      feedUrl: 'https://example.com/feed.xml',
    );

    test('showFromItunes keeps shows with a feed and drops the rest', () {
      final parsed = PodcastSource.showFromItunes({
        'collectionId': 99,
        'collectionName': 'My Show',
        'artistName': 'Publisher',
        'artworkUrl600': 'https://example.com/art.jpg',
        'feedUrl': 'https://example.com/rss',
        'primaryGenreName': 'Technology',
        'trackCount': 12,
      });
      expect(parsed, isNotNull);
      expect(parsed!.id, 'itunes:99');
      expect(parsed.title, 'My Show');
      expect(parsed.episodeCount, 12);
      expect(PodcastSource.showFromItunes({'collectionName': 'No feed'}), isNull);
      expect(PodcastSource.showFromItunes({'feedUrl': 'https://x'}), isNull);
    });

    test('parseFeed extracts playable episodes and skips items without audio', () {
      final episodes = PodcastSource.parseFeed(sampleFeed, show);
      expect(episodes.length, 3);
      expect(episodes.map((e) => e.title).toList(), ['Episode One', 'Episode Two', 'Episode Four']);
      expect(episodes[0].uri, 'https://cdn.example.com/ep1.mp3');
      expect(episodes[0].artist, 'Test Show');
      expect(episodes[0].artworkUrl, 'https://example.com/show.jpg');
      expect(episodes[0].kind, TrackKind.episode);
      expect(episodes[0].duration, const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(episodes[0].description, 'First & best episode.');
      expect(episodes[1].artworkUrl, 'https://example.com/ep2.jpg');
      expect(episodes[1].duration, const Duration(seconds: 754));
      expect(episodes[2].uri, 'https://cdn.example.com/ep4.mp3');
      // Ids are stable for the same guid.
      final again = PodcastSource.parseFeed(sampleFeed, show);
      expect(again[0].id, episodes[0].id);
    });

    test('parseFeed throws a SourceException on invalid xml', () {
      expect(() => PodcastSource.parseFeed('<not xml', show), throwsA(anything));
    });

    test('parseItunesDuration handles seconds, mm:ss and hh:mm:ss', () {
      expect(PodcastSource.parseItunesDuration('90'), const Duration(seconds: 90));
      expect(PodcastSource.parseItunesDuration('01:30'), const Duration(minutes: 1, seconds: 30));
      expect(PodcastSource.parseItunesDuration('1:00:00'), const Duration(hours: 1));
      expect(PodcastSource.parseItunesDuration('12:34.5'), const Duration(minutes: 12, seconds: 34, milliseconds: 500));
      expect(PodcastSource.parseItunesDuration(''), isNull);
      expect(PodcastSource.parseItunesDuration('abc'), isNull);
    });
  });

  group('SubsonicSource', () {
    const config = SubsonicConfig(
      serverUrl: 'music.example.com/',
      username: 'alice',
      password: 'secret',
    );

    test('builds a playable stream URL with token auth', () {
      final source = SubsonicSource(() => config);
      final track = source.trackFromSong(config, {
        'id': 42,
        'title': 'Song Title',
        'artist': 'Artist',
        'album': 'Album',
        'duration': 245,
        'coverArt': 'cov-1',
      });
      expect(track, isNotNull);
      expect(track!.id, 'subsonic:42');
      expect(track.sourceId, 'subsonic');
      expect(track.duration, const Duration(seconds: 245));
      final uri = Uri.parse(track.uri);
      expect(uri.scheme, 'https');
      expect(uri.host, 'music.example.com');
      expect(uri.path, '/rest/getStream.view');
      expect(uri.queryParameters['id'], '42');
      expect(uri.queryParameters['u'], 'alice');
      expect(uri.queryParameters['t'], isNotNull);
      expect(uri.queryParameters['s'], isNotNull);
      expect(track.artworkUrl, contains('/rest/getCoverArt.view'));
      expect(Uri.parse(track.artworkUrl!).queryParameters['id'], 'cov-1');
    });

    test('returns null for songs without id or title', () {
      final source = SubsonicSource(() => config);
      expect(source.trackFromSong(config, {'id': 1}), isNull);
      expect(source.trackFromSong(config, {'title': 'No id'}), isNull);
    });

    test('isAvailable depends on a complete config', () {
      expect(SubsonicSource(() => config).isAvailable, isTrue);
      expect(SubsonicSource(() => null).isAvailable, isFalse);
      expect(
        SubsonicSource(() => const SubsonicConfig(serverUrl: '', username: 'a', password: 'b'))
            .isAvailable,
        isFalse,
      );
    });
  });
}
