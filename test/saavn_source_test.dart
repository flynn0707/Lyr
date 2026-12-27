import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyr/data/sources/content_source.dart';
import 'package:lyr/data/services/youtube_audio_service.dart';
import 'package:lyr/data/sources/saavn_source.dart';
import 'package:lyr/models/music_collection.dart';
import 'package:lyr/models/track.dart';

const _primary = 'https://primary.test';
const _fallback = 'https://fallback.test';

/// A YouTube service whose requests always fail, so JioSaavn tests never touch
/// the network unless a test injects its own fake YouTube client.
YouTubeAudioService _offlineYouTube() => YouTubeAudioService(
      client: MockClient((_) async => http.Response('offline', 503)),
      invidiousBases: const ['https://invidious.test'],
    );

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _searchSong({
  String id = 'KGfDrbWe',
  String name = 'Kesariya',
  String primaryArtists = 'Pritam, Arijit Singh',
  String? download320 = 'https://aac.saavncdn.com/a_320.mp4',
}) {
  return {
    'id': id,
    'name': name,
    'album': {'id': '1', 'name': 'Brahmastra'},
    'year': '2022',
    'duration': '268',
    'primaryArtists': primaryArtists,
    'image': [
      {'quality': '50x50', 'link': 'https://c.saavncdn.com/a-50x50.jpg'},
      {'quality': '150x150', 'link': 'https://c.saavncdn.com/a-150x150.jpg'},
      {'quality': '500x500', 'link': 'https://c.saavncdn.com/a-500x500.jpg'},
    ],
    'downloadUrl': [
      {'quality': '96kbps', 'link': 'https://aac.saavncdn.com/a_96.mp4'},
      {'quality': '160kbps', 'link': 'https://aac.saavncdn.com/a_160.mp4'},
      if (download320 != null) {'quality': '320kbps', 'link': download320},
    ],
    'url': 'https://www.jiosaavn.com/song/kesariya/abc',
    'language': 'hindi',
  };
}

Map<String, dynamic> _modulesPayload() => {
      'status': 'success',
      'data': {
        'trending': {
          'songs': [
            {
              'id': 'tr1',
              'name': 'Mi Chico &amp; More',
              'duration': '200',
              'year': '2026',
              'album': {'name': 'Single'},
              'artists': [
                {'name': 'DJ Goja', 'role': ''},
                {'name': 'Jason Derulo', 'role': 'singer'},
                {'name': 'Melody', 'role': 'singer'},
              ],
              'image': [
                {'quality': '500x500', 'link': 'https://c.saavncdn.com/t-500x500.jpg'},
              ],
              'downloadUrl': [
                {'quality': '320kbps', 'link': 'https://aac.saavncdn.com/t_320.mp4'},
              ],
            },
            {
              'id': 'tr2',
              'name': 'Under The Influence',
              'duration': '190',
              'artists': [
                {'name': 'Chris Brown', 'role': 'singer'},
              ],
              'image': [
                {'quality': '50x50', 'link': 'https://c.saavncdn.com/u-50x50.jpg'},
              ],
              'downloadUrl': [
                {'quality': '160kbps', 'link': 'https://aac.saavncdn.com/u_160.mp4'},
              ],
            },
          ],
          'albums': [],
        },
        'charts': [
          {
            'id': 'c1',
            'title': 'Most Searched Songs - English',
            'subtitle': 'JioSaavn',
            'image': [
              {'quality': '500x500', 'link': 'https://c.saavncdn.com/c1.jpg'},
            ],
            'songCount': '30',
          },
        ],
        'albums': [
          {
            'id': 'a1',
            'name': 'Avengers: Doomsday',
            'year': '2026',
            'songCount': '29',
            'primaryArtists': [],
            'artists': [
              {'name': 'Alan Silvestri', 'role': 'music'},
            ],
            'image': [
              {'quality': '500x500', 'link': 'https://c.saavncdn.com/a1.jpg'},
            ],
          },
        ],
        'playlists': [
          {
            'id': 'p1',
            'title': 'MARVELous Heroes',
            'subtitle': 'Just Updated',
            'image': [
              {'quality': '500x500', 'link': 'https://c.saavncdn.com/p1.jpg'},
            ],
          },
        ],
      },
    };

void main() {
  group('SaavnSource parsing', () {
    test('maps a search song to a 320 kbps track with the largest artwork', () {
      final track = SaavnSource.trackFromJson(_searchSong(name: 'Tum Hi Ho &amp; More'));
      expect(track, isNotNull);
      expect(track!.id, 'saavn:KGfDrbWe');
      expect(track.sourceId, 'saavn');
      expect(track.title, 'Tum Hi Ho & More');
      expect(track.artist, 'Pritam, Arijit Singh');
      expect(track.album, 'Brahmastra');
      expect(track.duration, const Duration(seconds: 268));
      expect(track.artworkUrl, 'https://c.saavncdn.com/a-500x500.jpg');
      expect(track.uri, 'https://aac.saavncdn.com/a_320.mp4');
      expect(track.kind, TrackKind.song);
      expect(track.isLive, isFalse);
      expect(track.extra['language'], 'hindi');
      expect(track.extra['year'], '2022');
    });

    test('falls back to the best available bitrate and artwork quality', () {
      final track = SaavnSource.trackFromJson(_searchSong(download320: null));
      expect(track, isNotNull);
      expect(track!.uri, 'https://aac.saavncdn.com/a_160.mp4');
    });

    test('uses singer credits from artist maps when primaryArtists is empty', () {
      final trending = _modulesPayload()['data'] as Map<String, dynamic>;
      final songs = (trending['trending'] as Map<String, dynamic>)['songs'] as List;
      final track = SaavnSource.trackFromJson(Map<String, dynamic>.from(songs[0] as Map));
      expect(track, isNotNull);
      expect(track!.title, 'Mi Chico & More');
      expect(track.artist, 'Jason Derulo, Melody');
      expect(track.album, 'Single');
      expect(track.duration, const Duration(seconds: 200));
    });

    test('reads artists and artwork from saavn.dev-style detail responses', () {
      final track = SaavnSource.trackFromJson({
        'id': 'kAVYusMh',
        'name': 'Mi Chico',
        'duration': 125,
        'artists': {
          'primary': [
            {'name': 'DJ Goja', 'role': 'primary_artists'},
            {'name': 'Jason Derulo', 'role': 'primary_artists'},
            {'name': 'Melody', 'role': 'primary_artists'},
            {'name': 'Fourth Name', 'role': 'primary_artists'},
          ],
          'featured': [],
          'all': [],
        },
        'album': {'id': '1', 'name': 'Single'},
        'image': [
          {'quality': '500x500', 'url': 'https://c.saavncdn.com/x-500.jpg'},
        ],
        'downloadUrl': [
          {'quality': '320kbps', 'url': 'https://aac.saavncdn.com/x_320.mp4'},
        ],
      });
      expect(track, isNotNull);
      expect(track!.artist, 'DJ Goja, Jason Derulo, Melody');
      expect(track.artworkUrl, 'https://c.saavncdn.com/x-500.jpg');
      expect(track.uri, 'https://aac.saavncdn.com/x_320.mp4');
      expect(track.duration, const Duration(seconds: 125));
      expect(track.album, 'Single');
    });

    test('falls back to all artists when no singer roles are listed', () {
      final track = SaavnSource.trackFromJson({
        'id': 'x1',
        'name': 'Song',
        'artists': [
          {'name': 'Composer A', 'role': 'music'},
          {'name': 'Composer B', 'role': ''},
        ],
        'image': [
          {'quality': '150x150', 'link': 'https://c.saavncdn.com/x-150.jpg'},
          {'quality': '500x500', 'link': 'https://c.saavncdn.com/x-500.jpg'},
        ],
        'downloadUrl': [
          {'quality': '320kbps', 'link': 'https://aac.saavncdn.com/x_320.mp4'},
        ],
      });
      expect(track, isNotNull);
      expect(track!.artist, 'Composer A, Composer B');
      expect(track.artworkUrl, 'https://c.saavncdn.com/x-500.jpg');
    });

    test('rejects songs with missing or unsafe ids, titles or stream urls', () {
      expect(SaavnSource.trackFromJson({..._searchSong(), 'id': ''}), isNull);
      expect(SaavnSource.trackFromJson({..._searchSong(), 'id': '../evil'}), isNull);
      expect(SaavnSource.trackFromJson({..._searchSong(), 'name': '  '}), isNull);
      expect(SaavnSource.trackFromJson({..._searchSong(), 'downloadUrl': []}), isNull);
      expect(
        SaavnSource.trackFromJson({
          ..._searchSong(),
          'downloadUrl': [
            {'quality': '320kbps', 'link': 'javascript:alert(1)'},
          ],
        }),
        isNull,
      );
    });

    test('parses albums and playlists into collections', () {
      final data = (_modulesPayload()['data'] as Map<String, dynamic>);
      final album = SaavnSource.albumFromJson(
        Map<String, dynamic>.from((data['albums'] as List).first as Map),
      );
      expect(album, isNotNull);
      expect(album!.id, 'a1');
      expect(album.kind, CollectionKind.album);
      expect(album.title, 'Avengers: Doomsday');
      expect(album.subtitle, 'Alan Silvestri');
      expect(album.year, '2026');
      expect(album.trackCount, 29);
      expect(album.key, 'saavn:album:a1');
      expect(album.kindLabel, 'Album');

      final playlist = SaavnSource.playlistFromJson(
        Map<String, dynamic>.from((data['charts'] as List).first as Map),
      );
      expect(playlist, isNotNull);
      expect(playlist!.kind, CollectionKind.playlist);
      expect(playlist.title, 'Most Searched Songs - English');
      expect(playlist.subtitle, '');
      expect(playlist.key, 'saavn:playlist:c1');
      expect(playlist.kindLabel, 'Playlist');
    });

    test('reads album artists from saavn.dev-style maps', () {
      final album = SaavnSource.albumFromJson({
        'id': 'al9',
        'name': 'Album X',
        'year': 2025,
        'songCount': 12,
        'artists': {
          'primary': [
            {'name': 'Artist One'},
            {'name': 'Artist Two'},
          ],
        },
        'image': [
          {'quality': '500x500', 'url': 'https://c.saavncdn.com/al9.jpg'},
        ],
      });
      expect(album, isNotNull);
      expect(album!.subtitle, 'Artist One, Artist Two');
      expect(album.year, '2025');
      expect(album.trackCount, 12);
      expect(album.artworkUrl, 'https://c.saavncdn.com/al9.jpg');
    });

    test('rawIdOf only accepts saavn track ids', () {
      expect(SaavnSource.rawIdOf('saavn:KGfDrbWe'), 'KGfDrbWe');
      expect(SaavnSource.rawIdOf('radio:abc'), isNull);
      expect(SaavnSource.rawIdOf('saavn:bad/id'), isNull);
    });
  });

  group('SaavnSource requests', () {
    test('homeSections builds music shelves from home modules and searches', () async {
      final requests = <Uri>[];
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          requests.add(request.url);
          if (request.url.host == 'primary.test' && request.url.path == '/modules') {
            return _json(_modulesPayload());
          }
          if (request.url.host == 'primary.test' && request.url.path == '/search/songs') {
            final query = request.url.queryParameters['query'];
            if (query == 'top hits') {
              return _json({
                'status': 'success',
                'data': {
                  'results': [_searchSong(id: 'hit1', name: 'Top Hit')],
                },
              });
            }
            if (query == 'bollywood hits') {
              return _json({
                'status': 'success',
                'data': {
                  'results': [
                    _searchSong(id: 'b1', name: 'Bollywood Song', primaryArtists: 'Singer'),
                    _searchSong(id: 'b2', name: 'Bollywood Song', primaryArtists: 'Singer'),
                    {'id': 'b3', 'name': 'No Stream', 'downloadUrl': []},
                    _searchSong(id: 'b4', name: 'Second Song', primaryArtists: 'Singer'),
                  ],
                },
              });
            }
          }
          return _json({'status': 'FAILED'}, 404);
        }),
      );

      final sections = await source.homeSections();
      final modulesRequest = requests.firstWhere((uri) => uri.path == '/modules');
      expect(modulesRequest.host, 'primary.test');
      expect(modulesRequest.queryParameters['language'], contains('hindi'));
      expect(
        requests.where((uri) => uri.path == '/search/songs').map((uri) => uri.queryParameters['query']).toSet(),
        {'top hits', 'bollywood hits', 'punjabi hits', 'lofi chill', 'english top hits'},
      );
      expect(sections.map((section) => section.title).toList(), [
        'Trending songs',
        'Top hits',
        'Top charts',
        'New albums',
        'Playlists for you',
        'Bollywood hits',
      ]);
      expect(sections[0].tracks.map((track) => track.id).toList(), ['saavn:tr1', 'saavn:tr2']);
      expect(sections[1].tracks.single.id, 'saavn:hit1');
      expect(sections[2].collections.single.kind, CollectionKind.playlist);
      expect(sections[3].collections.single.title, 'Avengers: Doomsday');
      expect(sections[4].collections.single.title, 'MARVELous Heroes');
      // Duplicate titles and unplayable entries are dropped from shelves.
      expect(sections[5].tracks.map((track) => track.id).toList(), ['saavn:b1', 'saavn:b4']);
    });

    test('trending songs without stream urls are hydrated from the fallback mirror', () async {
      final payload = _modulesPayload();
      final data = payload['data'] as Map<String, dynamic>;
      final trending = data['trending'] as Map<String, dynamic>;
      trending['songs'] = [
        {
          'id': 'kAVYusMh',
          'name': 'Mi Chico &amp; More',
          'duration': '125',
          'primaryArtists': [
            {'name': 'DJ Goja'},
            {'name': 'Jason Derulo'},
          ],
          'image': [
            {'quality': '150x150', 'link': 'https://c.saavncdn.com/t-150.jpg'},
            {'quality': '500x500', 'link': 'https://c.saavncdn.com/t-500.jpg'},
          ],
          'album': {'name': 'Single'},
        },
        {'id': 'bad id!', 'name': 'Broken'},
      ];
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.host == 'primary.test' && request.url.path == '/modules') {
            return _json(payload);
          }
          if (request.url.host == 'fallback.test' && request.url.path == '/songs/kAVYusMh') {
            return _json({
              'status': 'success',
              'data': [
                _searchSong(
                  id: 'kAVYusMh',
                  name: 'Mi Chico &amp; More',
                  primaryArtists: 'DJ Goja, Jason Derulo',
                ),
              ],
            });
          }
          return _json({'status': 'FAILED'}, 404);
        }),
      );

      final sections = await source.homeSections();
      expect(
        sections.map((section) => section.title).toList(),
        ['Trending songs', 'Top charts', 'New albums', 'Playlists for you'],
      );
      final track = sections.first.tracks.single;
      expect(track.id, 'saavn:kAVYusMh');
      expect(track.title, 'Mi Chico & More');
      expect(track.artist, 'DJ Goja, Jason Derulo');
      expect(track.uri, 'https://aac.saavncdn.com/a_320.mp4');
    });

    test('home falls back to searches when the primary mirror is down', () async {
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.host == 'primary.test') return _json({'status': 'FAILED'}, 503);
          if (request.url.path == '/search/songs') {
            final query = request.url.queryParameters['query'];
            if (query == 'top hits') {
              return _json({
                'status': 'success',
                'data': {
                  'results': [_searchSong(id: 'h1', name: 'Top Hit')],
                },
              });
            }
            if (query == 'bollywood hits') {
              return _json({
                'status': 'success',
                'data': {
                  'results': [_searchSong(id: 'h2', name: 'Bollywood Song')],
                },
              });
            }
          }
          return _json({'status': 'FAILED'}, 404);
        }),
      );

      final sections = await source.homeSections();
      expect(sections.map((section) => section.title).toList(), ['Top hits', 'Bollywood hits']);
      expect(sections[0].tracks.single.title, 'Top Hit');
      expect(sections[1].tracks.single.title, 'Bollywood Song');
    });

    test('home throws a SourceException when every mirror fails', () async {
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async => _json({'status': 'FAILED'}, 503)),
      );
      await expectLater(source.homeSections(), throwsA(isA<SourceException>()));
    });

    test('search returns songs first and albums second', () async {
      final requests = <Uri>[];
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/search/songs') {
            return _json({
              'status': 'success',
              'data': {
                'results': [
                  _searchSong(id: 's1', name: 'Tum Hi Ho'),
                  {'id': 'broken', 'name': 'No stream', 'downloadUrl': []},
                  _searchSong(id: 's1', name: 'Duplicate id'),
                ],
              },
            });
          }
          if (request.url.path == '/search/albums') {
            return _json({
              'status': 'success',
              'data': {
                'results': [
                  {
                    'id': 'al1',
                    'name': 'Aashiqui 2',
                    'year': '2013',
                    'primaryArtists': 'Mithoon, Jeet Gannguli',
                    'image': [
                      {'quality': '500x500', 'link': 'https://c.saavncdn.com/al1.jpg'},
                    ],
                  },
                ],
              },
            });
          }
          return _json({'status': 'FAILED'}, 404);
        }),
      );

      final groups = await source.search('  arijit  ');
      expect(groups.map((group) => group.title).toList(), ['Songs', 'Albums']);
      expect(groups[0].tracks.map((track) => track.id).toList(), ['saavn:s1']);
      expect(groups[0].tracks.single.title, 'Tum Hi Ho');
      expect(groups[1].collections.single.subtitle, 'Mithoon, Jeet Gannguli');
      expect(groups[1].collections.single.trackCount, isNull);

      final songRequest = requests.firstWhere((uri) => uri.path == '/search/songs');
      final albumRequest = requests.firstWhere((uri) => uri.path == '/search/albums');
      expect(songRequest.host, 'primary.test');
      expect(songRequest.queryParameters['query'], 'arijit');
      expect(songRequest.queryParameters['limit'], '30');
      expect(albumRequest.queryParameters['limit'], '10');
    });

    test('search falls back to the second mirror for songs', () async {
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.host == 'primary.test') return _json({'status': 'FAILED'}, 503);
          if (request.url.path == '/search/songs') {
            return _json({
              'status': 'success',
              'data': {
                'results': [_searchSong(id: 'fb1', name: 'From Fallback')],
              },
            });
          }
          return _json({'status': 'FAILED'}, 404);
        }),
      );
      final groups = await source.search('kesariya');
      expect(groups.single.title, 'Songs');
      expect(groups.single.tracks.single.title, 'From Fallback');
    });

    test('search throws when all mirrors fail', () async {
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async => _json({'status': 'FAILED'}, 503)),
      );
      await expectLater(source.search('anything'), throwsA(isA<SourceException>()));
    });

    test('empty search returns nothing without any request', () async {
      var calls = 0;
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async {
          calls++;
          return _json({});
        }),
      );
      expect(await source.search('   '), isEmpty);
      expect(calls, 0);
    });

    test('collectionTracks loads album and playlist songs', () async {
      final requestedPaths = <String>[];
      String? playlistLimit;
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          requestedPaths.add(request.url.path);
          if (request.url.path == '/playlists') {
            playlistLimit = request.url.queryParameters['limit'];
          }
          final id = request.url.queryParameters['id'];
          if (request.url.path == '/albums' && id == 'a1') {
            return _json({
              'status': 'success',
              'data': {
                'id': 'a1',
                'name': 'Album',
                'songs': [_searchSong(id: 'al-song-1'), _searchSong(id: 'al-song-2')],
              },
            });
          }
          if (request.url.path == '/playlists' && id == 'c1') {
            return _json({
              'status': 'success',
              'data': {
                'id': 'c1',
                'name': 'Chart',
                'songs': [_searchSong(id: 'pl-song-1')],
              },
            });
          }
          return _json({'status': 'FAILED'}, 404);
        }),
      );

      const album = MusicCollection(
        id: 'a1',
        sourceId: 'saavn',
        kind: CollectionKind.album,
        title: 'Album',
      );
      final albumTracks = await source.collectionTracks(album);
      expect(albumTracks.map((track) => track.id).toList(), ['saavn:al-song-1', 'saavn:al-song-2']);

      const playlist = MusicCollection(
        id: 'c1',
        sourceId: 'saavn',
        kind: CollectionKind.playlist,
        title: 'Chart',
      );
      final playlistTracks = await source.collectionTracks(playlist);
      expect(playlistTracks.single.id, 'saavn:pl-song-1');
      expect(playlistLimit, '50');

      const foreign = MusicCollection(
        id: 'x',
        sourceId: 'radio',
        kind: CollectionKind.album,
        title: 'Other source',
      );
      expect(await source.collectionTracks(foreign), isEmpty);
      expect(requestedPaths, ['/albums', '/playlists']);
    });

    test('resolve refreshes a stream url from the fallback mirror and tolerates failure', () async {
      final refreshed = _searchSong(id: 'KGfDrbWe', download320: 'https://aac.saavncdn.com/fresh_320.mp4');
      final source = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.host == 'fallback.test' && request.url.path == '/songs/KGfDrbWe') {
            return _json({
              'status': 'success',
              'data': [refreshed],
            });
          }
          return _json({'status': 'FAILED'}, 500);
        }),
      );

      const original = Track(
        id: 'saavn:KGfDrbWe',
        title: 'Kesariya',
        uri: 'https://aac.saavncdn.com/old_320.mp4',
        sourceId: 'saavn',
        duration: Duration(seconds: 268),
      );
      final resolved = await source.resolve(original);
      expect(resolved.uri, 'https://aac.saavncdn.com/fresh_320.mp4');
      expect(resolved.artist, 'Pritam, Arijit Singh');

      final failing = SaavnSource(youtube: _offlineYouTube(), 
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async => _json({'status': 'FAILED'}, 500)),
      );
      final unchanged = await failing.resolve(original);
      expect(unchanged.uri, original.uri);

      const nonSaavn = Track(id: 'radio:1', title: 'Station', uri: 'https://x/live', sourceId: 'radio');
      expect((await failing.resolve(nonSaavn)).uri, nonSaavn.uri);
    });

    test('falls through to an extra mirror when primary and fallback are down', () async {
      final requests = <String>[];
      final source = SaavnSource(
        youtube: _offlineYouTube(),
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        extraBaseUrls: const ['https://down-extra.test/api', 'https://extra.test/api'],
        client: MockClient((request) async {
          requests.add('${request.url.host}${request.url.path}');
          if (request.url.host == 'primary.test') return _json({'error': 'payment required'}, 402);
          if (request.url.host == 'fallback.test') return http.Response('error code: 1027', 429);
          if (request.url.host == 'down-extra.test') return _json({'success': false}, 404);
          if (request.url.host == 'extra.test') {
            if (request.url.path == '/api/search/songs') {
              return _json({
                'success': true,
                'data': {
                  'results': [_searchSong(id: 'm1', name: 'From Extra')],
                },
              });
            }
            if (request.url.path == '/api/playlists') {
              return _json({
                'success': true,
                'data': {
                  'name': 'List',
                  'songs': [_searchSong(id: 'p1', name: 'Playlist Song')],
                },
              });
            }
            if (request.url.path == '/api/songs/m1') {
              return _json({
                'success': true,
                'data': [
                  _searchSong(id: 'm1', name: 'From Extra', download320: 'https://aac.saavncdn.com/fresh.mp4'),
                ],
              });
            }
          }
          return _json({'error': 'not found'}, 404);
        }),
      );

      final groups = await source.search('extra');
      expect(groups.single.tracks.single.id, 'saavn:m1');
      expect(groups.single.tracks.single.title, 'From Extra');
      expect(requests, contains('extra.test/api/search/songs'));

      // The healthy mirror is remembered and used directly from now on.
      requests.clear();
      const playlist = MusicCollection(
        id: 'p1',
        sourceId: 'saavn',
        kind: CollectionKind.playlist,
        title: 'List',
      );
      final tracks = await source.collectionTracks(playlist);
      expect(tracks.single.id, 'saavn:p1');
      expect(requests, ['extra.test/api/playlists']);

      requests.clear();
      const original = Track(
        id: 'saavn:m1',
        title: 'From Extra',
        uri: 'https://aac.saavncdn.com/old.mp4',
        sourceId: 'saavn',
      );
      final resolved = await source.resolve(original);
      expect(resolved.uri, 'https://aac.saavncdn.com/fresh.mp4');
      expect(requests, ['extra.test/api/songs/m1']);
    });

    test('treats a 200 error envelope as a mirror failure and tries the next one', () async {
      final source = SaavnSource(
        youtube: _offlineYouTube(),
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.host == 'primary.test') {
            return _json({'success': false, 'message': 'quota exceeded'});
          }
          if (request.url.host == 'fallback.test' &&
              request.url.path == '/search/songs') {
            return _json({
              'success': true,
              'data': {
                'results': [_searchSong(id: 'ok1', name: 'Still Plays')],
              },
            });
          }
          return _json({'error': 'not found'}, 404);
        }),
      );

      final groups = await source.search('still plays');
      expect(groups.single.tracks.single.id, 'saavn:ok1');
      expect(groups.single.tracks.single.title, 'Still Plays');
    });

    test('home builds playlist and album shelves from search when modules are unavailable', () async {
      final source = SaavnSource(
        youtube: _offlineYouTube(),
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        extraBaseUrls: const ['https://extra.test/api'],
        client: MockClient((request) async {
          if (request.url.host != 'extra.test') {
            return request.url.path == '/modules'
                ? _json({'error': 'payment required'}, 402)
                : _json({'error': 'rate limited'}, 429);
          }
          final path = request.url.path;
          final query = request.url.queryParameters['query'] ?? '';
          if (path == '/api/search/songs') {
            if (query == 'top hits') {
              return _json({
                'success': true,
                'data': {
                  'results': [_searchSong(id: 'h1', name: 'Top Hit')],
                },
              });
            }
            if (query == 'bollywood hits') {
              return _json({
                'success': true,
                'data': {
                  'results': [_searchSong(id: 'b1', name: 'Bollywood Song')],
                },
              });
            }
            return _json({'success': true, 'data': {'results': []}});
          }
          if (path == '/api/search/playlists') {
            if (query == 'bollywood hits') {
              return _json({
                'success': true,
                'data': {
                  'results': [
                    {
                      'id': 'pl1',
                      'name': 'Bollywood Hits',
                      'image': [
                        {'quality': '500x500', 'url': 'https://c.saavncdn.com/pl1.jpg'},
                      ],
                      'songCount': 25,
                    },
                    {'id': 'pl1', 'name': 'Duplicate'},
                  ],
                },
              });
            }
            return _json({'success': true, 'data': {'results': []}});
          }
          if (path == '/api/search/albums') {
            if (query == 'top hits') {
              return _json({
                'success': true,
                'data': {
                  'results': [
                    {
                      'id': 'al1',
                      'name': 'Top Album',
                      'year': 2026,
                      'image': [
                        {'quality': '500x500', 'url': 'https://c.saavncdn.com/al1.jpg'},
                      ],
                      'artists': {
                        'primary': [
                          {'name': 'Singer One'},
                          {'name': 'Singer Two'},
                        ],
                      },
                    },
                  ],
                },
              });
            }
            return _json({'success': true, 'data': {'results': []}});
          }
          return _json({'success': false}, 404);
        }),
      );

      final sections = await source.homeSections();
      expect(sections.map((section) => section.title).toList(), [
        'Top hits',
        'New albums',
        'Playlists for you',
        'Bollywood hits',
      ]);
      expect(sections[0].tracks.single.id, 'saavn:h1');
      final album = sections[1].collections.single;
      expect(album.id, 'al1');
      expect(album.title, 'Top Album');
      expect(album.subtitle, 'Singer One, Singer Two');
      expect(album.artworkUrl, 'https://c.saavncdn.com/al1.jpg');
      final playlist = sections[2].collections.single;
      expect(playlist.id, 'pl1');
      expect(playlist.title, 'Bollywood Hits');
      expect(playlist.trackCount, 25);
      expect(playlist.artworkUrl, 'https://c.saavncdn.com/pl1.jpg');
      expect(sections[3].tracks.single.id, 'saavn:b1');
    });
  });

  group('SaavnSource YouTube fallback', () {
    const ytId1 = 'BddP6PYo2gs';
    const ytId2 = 'W1S9AbHpWFY';
    const ytId3 = 'gEgC9K_dIOs';

    YouTubeAudioService fakeYouTube() => YouTubeAudioService(
          invidiousBases: const ['https://invidious.test'],
          client: MockClient((request) async {
            // InnerTube is blocked in tests so the Invidious transport is used.
            if (request.url.host == 'www.youtube.com') return _json({'status': 'FAILED'}, 503);
            if (request.url.host == 'invidious.test' && request.url.path == '/api/v1/search') {
              final q = request.url.queryParameters['q'] ?? '';
              if (q == 'top hits') {
                return _json([
                  {'type': 'video', 'videoId': ytId1, 'title': 'Top Hit One', 'author': 'Label One', 'lengthSeconds': 200},
                  {'type': 'video', 'videoId': ytId2, 'title': 'Top Hit One', 'author': 'Label One', 'lengthSeconds': 201},
                  {'type': 'video', 'videoId': ytId3, 'title': 'Top Hit Two', 'author': 'Label Two', 'lengthSeconds': 150},
                ]);
              }
              if (q == 'bollywood hits') {
                return _json([
                  {'type': 'video', 'videoId': 'bbbbbbbbbbb', 'title': 'Bollywood Track', 'author': 'Label', 'lengthSeconds': 240},
                ]);
              }
              return _json([]);
            }
            return _json({'status': 'FAILED'}, 404);
          }),
        );

    test('home falls back to YouTube shelves when every JioSaavn mirror fails', () async {
      final source = SaavnSource(
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async => _json({'status': 'FAILED'}, 503)),
        youtube: fakeYouTube(),
      );
      final sections = await source.homeSections();
      expect(
        sections.map((section) => section.title).toList(),
        ['Top hits', 'Bollywood hits'],
      );
      // Duplicate titles and authors are removed from the shelf.
      expect(sections[0].tracks.map((track) => track.id).toList(), ['youtube:$ytId1', 'youtube:$ytId3']);
      final track = sections[0].tracks.first;
      expect(track.sourceId, 'youtube');
      expect(track.uri, 'youtube://$ytId1');
      expect(track.title, 'Top Hit One');
      expect(track.artist, 'Label One');
      expect(track.artworkUrl, 'https://i.ytimg.com/vi/$ytId1/hqdefault.jpg');
      expect(track.duration, const Duration(seconds: 200));
      expect(track.extra['videoId'], ytId1);
      expect(sections[1].tracks.single.id, 'youtube:bbbbbbbbbbb');
    });

    test('search falls back to YouTube when JioSaavn requests fail', () async {
      final source = SaavnSource(
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async => _json({'status': 'FAILED'}, 503)),
        youtube: fakeYouTube(),
      );
      final groups = await source.search('top hits');
      expect(groups.single.title, 'Songs');
      expect(groups.single.tracks.map((track) => track.id).toList(),
          ['youtube:$ytId1', 'youtube:$ytId2', 'youtube:$ytId3']);
      expect(groups.single.tracks.first.uri, 'youtube://$ytId1');
    });

    test('search falls back to YouTube when JioSaavn has no songs for the query', () async {
      final source = SaavnSource(
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.path == '/search/songs') {
            return _json({'status': 'success', 'data': {'results': []}});
          }
          if (request.url.path == '/search/albums') {
            return _json({
              'status': 'success',
              'data': {
                'results': [
                  {'id': 'al1', 'name': 'Album Name', 'primaryArtists': 'Artist'},
                ],
              },
            });
          }
          return _json({'status': 'FAILED'}, 404);
        }),
        youtube: fakeYouTube(),
      );
      final groups = await source.search('top hits');
      expect(groups.map((group) => group.title).toList(), ['Songs', 'Albums']);
      expect(groups[0].tracks, isNotEmpty);
      expect(groups[1].collections.single.title, 'Album Name');
    });

    test('search throws when both JioSaavn and the YouTube fallback fail', () async {
      final source = SaavnSource(
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((_) async => _json({'status': 'FAILED'}, 503)),
        youtube: _offlineYouTube(),
      );
      await expectLater(source.search('anything'), throwsA(isA<SourceException>()));
    });

    test('normal search never touches YouTube when JioSaavn returns songs', () async {
      var youtubeCalls = 0;
      final youtube = YouTubeAudioService(
        invidiousBases: const ['https://invidious.test'],
        client: MockClient((_) async {
          youtubeCalls++;
          return _json({'status': 'FAILED'}, 500);
        }),
      );
      final source = SaavnSource(
        baseUrl: _primary,
        fallbackBaseUrl: _fallback,
        client: MockClient((request) async {
          if (request.url.path == '/search/songs') {
            return _json({
              'status': 'success',
              'data': {
                'results': [_searchSong(id: 's1')],
              },
            });
          }
          if (request.url.path == '/search/albums') {
            return _json({'status': 'success', 'data': {'results': []}});
          }
          return _json({'status': 'FAILED'}, 404);
        }),
        youtube: youtube,
      );
      final groups = await source.search('kesariya');
      expect(groups.single.title, 'Songs');
      expect(groups.single.tracks.single.id, 'saavn:s1');
      expect(youtubeCalls, 0);
    });
  });
}
