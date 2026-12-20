import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/core/widgets/artwork.dart';
import 'package:lyr/core/widgets/empty_state.dart';
import 'package:lyr/core/widgets/show_card.dart';
import 'package:lyr/core/widgets/track_tile.dart';
import 'package:lyr/data/sources/content_source.dart';
import 'package:lyr/models/podcast_show.dart';
import 'package:lyr/models/track.dart';
import 'package:lyr/ui/search/search_page.dart';

void main() {
  testWidgets('EmptyState shows its content and runs the action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EmptyState(
          icon: Icons.music_note_rounded,
          title: 'Nothing here',
          message: 'Add something first',
          action: FilledButton(onPressed: () => tapped = true, child: const Text('Go')),
        ),
      ),
    ));
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Add something first'), findsOneWidget);
    await tester.tap(find.text('Go'));
    expect(tapped, isTrue);
  });

  testWidgets('TrackTile shows track details and handles taps and the menu button', (tester) async {
    var tapped = false;
    var more = false;
    const track = Track(
      id: 'radio:1',
      title: 'Smooth Jazz',
      artist: 'Live radio · India',
      uri: 'https://example.com/live',
      sourceId: 'radio',
      isLive: true,
      kind: TrackKind.radio,
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TrackTile(track: track, onTap: () => tapped = true, onMore: () => more = true),
      ),
    ));
    expect(find.text('Smooth Jazz'), findsOneWidget);
    expect(find.text('Live radio · India'), findsOneWidget);
    await tester.tap(find.text('Smooth Jazz'));
    await tester.tap(find.byTooltip('More options'));
    expect(tapped, isTrue);
    expect(more, isTrue);
  });

  testWidgets('Artwork placeholder and ShowCard render without network', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const Artwork(url: null, size: 48, icon: Icons.radio_rounded),
            ShowCard(
              show: const PodcastShow(
                id: 's1',
                title: 'Daily Brief',
                publisher: 'Newsroom',
                feedUrl: 'https://example.com/rss',
              ),
              onTap: () {},
              width: 120,
            ),
          ],
        ),
      ),
    ));
    expect(find.byIcon(Icons.radio_rounded), findsOneWidget);
    expect(find.text('Daily Brief'), findsOneWidget);
    expect(find.text('Newsroom'), findsOneWidget);
  });

  testWidgets('TrackTile shows episode progress and a finished mark', (tester) async {
    const episode = Track(
      id: 'podcast:1',
      title: 'Episode 1',
      artist: 'Show',
      uri: 'https://example.com/ep1.mp3',
      sourceId: 'podcasts',
      kind: TrackKind.episode,
    );
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            TrackTile(track: episode, showArtwork: false, progress: 0.5),
            TrackTile(track: episode, showArtwork: false, progress: 1.0, isFinished: true),
          ],
        ),
      ),
    ));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('SearchingAcrossList wraps long source descriptions without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sources = [
      _FakeSource(
        name: 'JioSaavn',
        description: 'Songs, albums and charts from JioSaavn (320 kbps AAC)',
      ),
      _FakeSource(
        name: 'Your music server',
        description: 'Your own Subsonic-compatible library (Navidrome, Gonic, Airsonic, Nextcloud Music)',
      ),
      _FakeSource(
        name: 'Podcasts',
        description: 'Shows and episodes from the Apple Podcasts directory and open RSS feeds',
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: SearchingAcrossList(sources: sources),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    for (final source in sources) {
      expect(find.text(source.name), findsOneWidget);
      expect(find.text(source.description), findsOneWidget);
    }
  });
}

class _FakeSource extends ContentSource {
  _FakeSource({required this.name, required this.description});

  @override
  final String name;

  @override
  final String description;

  @override
  String get id => name;

  @override
  IconData get icon => Icons.library_music_rounded;

  @override
  bool get isAvailable => true;

  @override
  Future<List<HomeSection>> homeSections() async => const [];

  @override
  Future<List<SearchGroup>> search(String query) async => const [];
}
