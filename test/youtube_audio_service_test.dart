import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyr/data/services/youtube_audio_service.dart';
import 'package:lyr/models/track.dart';

const _invidious = 'https://invidious.test';
const _videoId = 'BddP6PYo2gs';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _innerTubeSearchPayload() => {
      'contents': {
        'twoColumnSearchResultsRenderer': {
          'primaryContents': {
            'sectionListRenderer': {
              'contents': [
                {
                  'itemSectionRenderer': {
                    'contents': [
                      {
                        'videoRenderer': {
                          'videoId': _videoId,
                          'title': {
                            'runs': [
                              {'text': 'Kesariya - Brahmāstra | '},
                              {'text': 'Arijit Singh'},
                            ],
                          },
                          'ownerText': {
                            'runs': [
                              {'text': 'Sony Music India'},
                            ],
                          },
                          'lengthText': {'simpleText': '4:28'},
                          'thumbnail': {
                            'thumbnails': [
                              {'url': 'https://i.ytimg.com/vi/$_videoId/hq1.jpg'},
                              {'url': 'https://i.ytimg.com/vi/$_videoId/hqdefault.jpg'},
                            ],
                          },
                        },
                      },
                      {
                        'videoRenderer': {
                          'videoId': 'bad',
                          'title': {'simpleText': 'Bad id'},
                        },
                      },
                      {
                        'videoRenderer': {
                          'videoId': 'KaraokeVid1',
                          'title': {'simpleText': 'Kesariya Karaoke'},
                          'longBylineText': {
                            'runs': [
                              {'text': 'Karaoke Hub'},
                            ],
                          },
                          'lengthText': {'simpleText': '4:28'},
                        },
                      },
                    ],
                  },
                },
              ],
            },
          },
        },
      },
    };

Map<String, dynamic> _playerPayload() => {
      'playabilityStatus': {'status': 'OK'},
      'streamingData': {
        'adaptiveFormats': [
          {
            'itag': 139,
            'mimeType': 'audio/mp4; codecs="mp4a.40.5"',
            'bitrate': 50152,
            'url': 'https://rr1.googlevideo.test/a_139.mp4',
          },
          {
            'itag': 140,
            'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
            'bitrate': 130677,
            'url': 'https://rr1.googlevideo.test/a_140.mp4',
          },
          {
            'itag': 251,
            'mimeType': 'audio/webm; codecs="opus"',
            'bitrate': 136544,
            'url': 'https://rr1.googlevideo.test/a_251.webm',
          },
          {
            'itag': 137,
            'mimeType': 'video/mp4; codecs="avc1.640028"',
            'bitrate': 4334157,
            'url': 'https://rr1.googlevideo.test/v_137.mp4',
          },
        ],
      },
    };

List<Map<String, dynamic>> _invidiousSearchPayload() => [
      {
        'type': 'video',
        'videoId': _videoId,
        'title': 'Kesariya - Brahmāstra | Arijit Singh',
        'author': 'Sony Music India',
        'lengthSeconds': 268,
      },
      {
        'type': 'video',
        'videoId': 'KaraokeVid1',
        'title': 'Kesariya Karaoke Version',
        'author': 'Karaoke Hub',
        'lengthSeconds': 268,
      },
      {
        'type': 'video',
        'videoId': 'gEgC9K_dIOs',
        'title': 'Kesariya - Film Version',
        'author': 'Label',
        'lengthSeconds': 262,
      },
      {'type': 'video', 'videoId': 'live1234567', 'title': 'Live now', 'author': 'News', 'liveNow': true},
      {'type': 'channel', 'author': 'Someone', 'authorId': 'UC123'},
      {'type': 'video', 'videoId': 'short', 'title': 'Bad id', 'author': 'X', 'lengthSeconds': 10},
    ];

Map<String, dynamic> _invidiousVideoPayload({bool mp4 = true, bool relativeOnly = false}) => {
      'title': 'Kesariya',
      'author': 'Sony Music India',
      'lengthSeconds': 268,
      'adaptiveFormats': [
        if (mp4 && !relativeOnly)
          {
            'itag': 139,
            'type': 'audio/mp4; codecs="mp4a.40.5"',
            'bitrate': '50152',
            'url': 'https://rr2.googlevideo.test/b_139.mp4',
          },
        if (mp4 && !relativeOnly)
          {
            'itag': 140,
            'type': 'audio/mp4; codecs="mp4a.40.2"',
            'bitrate': '130677',
            'url': 'https://rr2.googlevideo.test/b_140.mp4',
          },
        {
          'itag': 251,
          'type': 'audio/webm; codecs="opus"',
          'bitrate': '136544',
          'url': relativeOnly ? '/videoplayback?id=rel' : 'https://rr2.googlevideo.test/b_251.webm',
        },
        {
          'itag': 137,
          'type': 'video/mp4; codecs="avc1.640028"',
          'bitrate': '4334157',
          'url': 'https://rr2.googlevideo.test/v.mp4',
        },
      ],
    };

void main() {
  group('parsing', () {
    test('parseInnerTubeSearch extracts video renderers and skips invalid ids', () {
      final videos = YouTubeAudioService.parseInnerTubeSearch(_innerTubeSearchPayload());
      expect(videos.map((video) => video.videoId).toList(), [_videoId, 'KaraokeVid1']);
      final first = videos.first;
      expect(first.title, 'Kesariya - Brahmāstra | Arijit Singh');
      expect(first.author, 'Sony Music India');
      expect(first.duration, const Duration(minutes: 4, seconds: 28));
      expect(first.thumbnail, 'https://i.ytimg.com/vi/$_videoId/hqdefault.jpg');
      expect(videos[1].author, 'Karaoke Hub');
    });

    test('parseInvidiousSearch skips live, non-video and malformed entries', () {
      final videos = YouTubeAudioService.parseInvidiousSearch(_invidiousSearchPayload());
      expect(videos.map((video) => video.videoId).toList(), [_videoId, 'KaraokeVid1', 'gEgC9K_dIOs']);
      expect(videos.first.title, 'Kesariya - Brahmāstra | Arijit Singh');
      expect(videos.first.author, 'Sony Music India');
      expect(videos.first.duration, const Duration(seconds: 268));
      expect(videos[2].duration, const Duration(seconds: 262));
      expect(videos.first.thumbnail, 'https://i.ytimg.com/vi/$_videoId/hqdefault.jpg');
      expect(YouTubeAudioService.parseInvidiousSearch('nope'), isEmpty);
    });

    test('parseLengthText handles m:ss, h:mm:ss and invalid input', () {
      expect(YouTubeAudioService.parseLengthText('3:45'), const Duration(minutes: 3, seconds: 45));
      expect(YouTubeAudioService.parseLengthText('1:02:03'), const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(YouTubeAudioService.parseLengthText('0:00'), isNull);
      expect(YouTubeAudioService.parseLengthText(''), isNull);
      expect(YouTubeAudioService.parseLengthText('live'), isNull);
    });

    test('pickInnerTubeAudioUrl prefers the highest-bitrate MP4 audio track', () {
      final formats = (_playerPayload()['streamingData'] as Map)['adaptiveFormats'] as List;
      expect(YouTubeAudioService.pickInnerTubeAudioUrl(formats), 'https://rr1.googlevideo.test/a_140.mp4');
    });

    test('pickInnerTubeAudioUrl falls back to Opus when no MP4 audio exists', () {
      final formats = [
        {'mimeType': 'audio/webm; codecs="opus"', 'bitrate': 49496, 'url': 'https://x/low.webm'},
        {'mimeType': 'audio/webm; codecs="opus"', 'bitrate': 136544, 'url': 'https://x/high.webm'},
        {'mimeType': 'video/mp4; codecs="avc1"', 'bitrate': 999999, 'url': 'https://x/video.mp4'},
        {'mimeType': 'audio/mp4', 'bitrate': 1, 'url': 'not-a-url'},
      ];
      expect(YouTubeAudioService.pickInnerTubeAudioUrl(formats), 'https://x/high.webm');
      expect(YouTubeAudioService.pickInnerTubeAudioUrl(const []), isNull);
    });

    test('pickInvidiousAudioUrl resolves relative URLs and prefers MP4', () {
      final withMp4 = _invidiousVideoPayload()['adaptiveFormats'] as List;
      expect(
        YouTubeAudioService.pickInvidiousAudioUrl(withMp4, _invidious),
        'https://rr2.googlevideo.test/b_140.mp4',
      );
      final relativeOnly = _invidiousVideoPayload(relativeOnly: true)['adaptiveFormats'] as List;
      expect(
        YouTubeAudioService.pickInvidiousAudioUrl(relativeOnly, _invidious),
        'https://invidious.test/videoplayback?id=rel',
      );
      expect(YouTubeAudioService.pickInvidiousAudioUrl(const [], _invidious), isNull);
    });

    test('YouTubeVideo.toTrack builds a lazy youtube:// track', () {
      const video = YouTubeVideo(
        videoId: _videoId,
        title: 'Kesariya',
        author: 'Sony Music India',
        duration: Duration(seconds: 268),
      );
      final track = video.toTrack();
      expect(track.id, 'youtube:$_videoId');
      expect(track.uri, 'youtube://$_videoId');
      expect(track.sourceId, 'youtube');
      expect(track.artist, 'Sony Music India');
      expect(track.artworkUrl, 'https://i.ytimg.com/vi/$_videoId/hqdefault.jpg');
      expect(track.duration, const Duration(seconds: 268));
      expect(track.extra['videoId'], _videoId);
      expect(const YouTubeVideo(videoId: _videoId, title: 'X').toTrack().artist, 'Unknown artist');
    });

    test('videoIdFromTrackId validates youtube track ids', () {
      expect(YouTubeAudioService.videoIdFromTrackId('youtube:$_videoId'), _videoId);
      expect(YouTubeAudioService.videoIdFromTrackId('saavn:$_videoId'), isNull);
      expect(YouTubeAudioService.videoIdFromTrackId('youtube:too-short'), isNull);
    });
  });

  group('search & streams', () {
    test('search uses InnerTube first on native platforms', () async {
      final bodies = <Map<String, dynamic>>[];
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com' && request.url.path == '/youtubei/v1/search') {
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            return _json(_innerTubeSearchPayload());
          }
          return _json({'error': 'should not be called'}, 500);
        }),
      );
      final videos = await service.search('Kesariya Arijit Singh', limit: 1);
      expect(videos.length, 1);
      expect(videos.single.videoId, _videoId);
      expect(bodies.length, 1);
      final client = (bodies.single['context'] as Map)['client'] as Map;
      expect(client['clientName'], 'WEB');
      expect(bodies.single['query'], 'Kesariya Arijit Singh');
      expect(await service.search('   '), isEmpty);
    });

    test('search falls back to Invidious when InnerTube fails', () async {
      late Uri captured;
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com') return _json({'error': 'down'}, 503);
          if (request.url.host == 'invidious.test' && request.url.path == '/api/v1/search') {
            captured = request.url;
            return _json(_invidiousSearchPayload());
          }
          return _json({'error': 'nope'}, 404);
        }),
      );
      final videos = await service.search('Kesariya Arijit Singh');
      expect(captured.queryParameters['q'], 'Kesariya Arijit Singh');
      expect(captured.queryParameters['type'], 'video');
      expect(videos.map((video) => video.videoId).toList(), [_videoId, 'KaraokeVid1', 'gEgC9K_dIOs']);
    });

    test('search throws YouTubeException when every transport fails', () async {
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((_) async => _json({'error': 'down'}, 503)),
      );
      await expectLater(service.search('anything'), throwsA(isA<YouTubeException>()));
    });

    test('streamUriFor resolves audio with the ANDROID_VR client and caches it', () async {
      var playerCalls = 0;
      Map<String, dynamic>? body;
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com' && request.url.path == '/youtubei/v1/player') {
            playerCalls++;
            body = jsonDecode(request.body) as Map<String, dynamic>;
            return _json(_playerPayload());
          }
          return _json({'error': 'should not be called'}, 500);
        }),
      );
      final uri = await service.streamUriFor(_videoId);
      expect(uri.toString(), 'https://rr1.googlevideo.test/a_140.mp4');
      final client = (body!['context'] as Map)['client'] as Map;
      expect(client['clientName'], 'ANDROID_VR');
      expect(body!['videoId'], _videoId);

      final again = await service.streamUriFor(_videoId);
      expect(again, uri);
      expect(playerCalls, 1);
    });

    test('streamUriFor falls back to Invidious when InnerTube is unplayable', () async {
      late Uri captured;
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com') {
            return _json({
              'playabilityStatus': {'status': 'ERROR'},
            });
          }
          if (request.url.host == 'invidious.test' && request.url.path == '/api/v1/videos/$_videoId') {
            captured = request.url;
            return _json(_invidiousVideoPayload());
          }
          return _json({'error': 'nope'}, 404);
        }),
      );
      final uri = await service.streamUriFor(_videoId);
      expect(uri.toString(), 'https://rr2.googlevideo.test/b_140.mp4');
      expect(captured.queryParameters['fields'], contains('adaptiveFormats'));
    });

    test('streamUriFor resolves relative Invidious URLs when only Opus exists', () async {
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com') return _json({'error': 'down'}, 503);
          if (request.url.host == 'invidious.test') {
            return _json(_invidiousVideoPayload(relativeOnly: true));
          }
          return _json({'error': 'nope'}, 404);
        }),
      );
      final uri = await service.streamUriFor(_videoId);
      expect(uri.toString(), 'https://invidious.test/videoplayback?id=rel');
    });

    test('streamUriFor rejects invalid ids and returns null when everything fails', () async {
      var calls = 0;
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((_) async {
          calls++;
          return _json({'error': 'down'}, 503);
        }),
      );
      expect(await service.streamUriFor('bad'), isNull);
      expect(calls, 0);
      expect(await service.streamUriFor(_videoId), isNull);
    });

    test('resolveTrack turns a youtube track into a playable stream', () async {
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com' && request.url.path == '/youtubei/v1/player') {
            return _json(_playerPayload());
          }
          return _json({'error': 'nope'}, 404);
        }),
      );
      const lazy = Track(
        id: 'youtube:$_videoId',
        title: 'Kesariya',
        uri: 'youtube://$_videoId',
        sourceId: 'youtube',
      );
      final resolved = await service.resolveTrack(lazy);
      expect(resolved, isNotNull);
      expect(resolved!.uri, 'https://rr1.googlevideo.test/a_140.mp4');
      expect(resolved.title, 'Kesariya');

      const saavn = Track(id: 'saavn:$_videoId', title: 'Kesariya', uri: 'https://x', sourceId: 'saavn');
      expect(await service.resolveTrack(saavn), isNull);
      expect(
        await service.resolveTrack(const Track(id: 'youtube:short', title: 'X', uri: 'y', sourceId: 'youtube')),
        isNull,
      );
    });
  });

  group('bestMatch & fallbackForTrack', () {
    test('bestMatch prefers the original recording over karaoke, teasers and unrelated videos', () {
      const candidates = [
        YouTubeVideo(videoId: 'karaoke1234', title: 'Kesariya Karaoke Version', author: 'Karaoke Hub', duration: Duration(seconds: 268)),
        YouTubeVideo(videoId: 'short123456', title: 'Kesariya - Teaser', author: 'Sony Music India', duration: Duration(seconds: 45)),
        YouTubeVideo(videoId: 'correct1234', title: 'Kesariya - Brahmāstra | Arijit Singh | Pritam', author: 'Sony Music India', duration: Duration(seconds: 268)),
        YouTubeVideo(videoId: 'other123456', title: 'Shape of You', author: 'Ed Sheeran', duration: Duration(seconds: 233)),
      ];
      final match = YouTubeAudioService.bestMatch(
        title: 'Kesariya',
        artist: 'Pritam, Arijit Singh',
        duration: const Duration(seconds: 268),
        candidates: candidates,
      );
      expect(match, isNotNull);
      expect(match!.videoId, 'correct1234');
    });

    test('bestMatch returns null when nothing matches the title', () {
      const candidates = [
        YouTubeVideo(videoId: 'other123456', title: 'Shape of You', author: 'Ed Sheeran', duration: Duration(seconds: 233)),
      ];
      expect(
        YouTubeAudioService.bestMatch(title: 'Kesariya', candidates: candidates),
        isNull,
      );
      expect(YouTubeAudioService.bestMatch(title: 'Kesariya', candidates: const []), isNull);
      expect(YouTubeAudioService.bestMatch(title: '   ', candidates: candidates), isNull);
    });

    test('fallbackForTrack finds the song on YouTube and keeps the original metadata', () async {
      String? searchQuery;
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((request) async {
          if (request.url.host == 'www.youtube.com' && request.url.path == '/youtubei/v1/search') {
            searchQuery = (jsonDecode(request.body) as Map<String, dynamic>)['query'] as String?;
            return _json(_innerTubeSearchPayload());
          }
          if (request.url.host == 'www.youtube.com' && request.url.path == '/youtubei/v1/player') {
            return _json(_playerPayload());
          }
          return _json({'error': 'nope'}, 404);
        }),
      );
      const sourceTrack = Track(
        id: 'saavn:KGfDrbWe',
        title: 'Kesariya',
        artist: 'Pritam, Arijit Singh',
        album: 'Brahmastra',
        artworkUrl: 'https://c.saavncdn.com/a-500x500.jpg',
        uri: 'https://aac.saavncdn.com/dead_320.mp4',
        sourceId: 'saavn',
        duration: Duration(seconds: 268),
      );
      final fallback = await service.fallbackForTrack(sourceTrack);
      expect(fallback, isNotNull);
      expect(fallback!.id, 'youtube:$_videoId');
      expect(fallback.sourceId, 'youtube');
      expect(fallback.title, 'Kesariya');
      expect(fallback.artist, 'Pritam, Arijit Singh');
      expect(fallback.album, 'Brahmastra');
      expect(fallback.artworkUrl, 'https://c.saavncdn.com/a-500x500.jpg');
      expect(fallback.uri, 'https://rr1.googlevideo.test/a_140.mp4');
      expect(fallback.duration, const Duration(seconds: 268));
      expect(fallback.extra['videoId'], _videoId);
      expect(fallback.extra['fallbackFrom'], 'saavn:KGfDrbWe');
      expect(fallback.extra['youtubeTitle'], contains('Kesariya'));
      expect(searchQuery, 'Kesariya Pritam Arijit Singh');
    });

    test('fallbackForTrack ignores live radio and returns null when YouTube is down', () async {
      final service = YouTubeAudioService(
        invidiousBases: const [_invidious],
        client: MockClient((_) async => _json({'error': 'down'}, 503)),
      );
      const radio = Track(
        id: 'radio:1',
        title: 'Station',
        uri: 'https://x/live',
        sourceId: 'radio',
        isLive: true,
        kind: TrackKind.radio,
      );
      expect(await service.fallbackForTrack(radio), isNull);

      const song = Track(
        id: 'saavn:KGfDrbWe',
        title: 'Kesariya',
        artist: 'Arijit Singh',
        uri: 'https://x/dead.mp4',
        sourceId: 'saavn',
      );
      expect(await service.fallbackForTrack(song), isNull);
    });
  });
}
