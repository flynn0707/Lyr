// Example plugin source for Lyr.
//
// 1. Copy this file into `lib/` (for example `lib/sources/archive_source.dart`).
//    The imports below use the package name so the file can also be analyzed
//    in place from `examples/`.
// 2. Register it in `bootstrap()` (lib/bootstrap.dart):
//
//      sources.register(ExampleArchiveSource());
//
// 3. Hot restart. Its shelf appears on Home and its results in Search.
//
// This example uses public-domain recordings hosted by the Internet Archive
// to show the shape of a real source. Replace the URLs with your own catalogue.

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:lyr/data/sources/content_source.dart';
import 'package:lyr/models/track.dart';

class ExampleArchiveSource extends ContentSource {
  final http.Client _client = http.Client();

  @override
  String get id => 'archive';

  @override
  String get name => 'Archive picks';

  @override
  String get description => 'Public-domain recordings from the Internet Archive';

  @override
  IconData get icon => Icons.public_rounded;

  @override
  bool get isAvailable => true;

  // A real source would fetch and parse a catalogue here. These are static
  // demo tracks so the example has no moving parts.
  static const List<Track> _catalogue = [
    Track(
      id: 'archive:demo-1',
      title: 'Demo Recording One',
      artist: 'Public Domain Performer',
      album: 'Archive Sessions',
      uri: 'https://archive.org/download/REPLACE_WITH_YOUR_ITEM/recording-1.mp3',
      sourceId: 'archive',
      duration: Duration(minutes: 3, seconds: 12),
      extra: {'license': 'Public domain'},
    ),
    Track(
      id: 'archive:demo-2',
      title: 'Demo Recording Two',
      artist: 'Public Domain Performer',
      album: 'Archive Sessions',
      uri: 'https://archive.org/download/REPLACE_WITH_YOUR_ITEM/recording-2.mp3',
      sourceId: 'archive',
      duration: Duration(minutes: 4, seconds: 5),
      extra: {'license': 'Public domain'},
    ),
    Track(
      id: 'archive:demo-3',
      title: 'Demo Recording Three',
      artist: 'Another Performer',
      album: 'Live at the Hall',
      uri: 'https://archive.org/download/REPLACE_WITH_YOUR_ITEM/recording-3.mp3',
      sourceId: 'archive',
      duration: Duration(minutes: 2, seconds: 48),
      extra: {'license': 'Public domain'},
    ),
  ];

  @override
  Future<List<HomeSection>> homeSections() async {
    // Use _client for real requests, e.g.:
    // final response = await _client.get(Uri.parse('https://example.com/api/featured'));
    // if (response.statusCode != 200) throw const SourceException('Archive is unavailable.');
    return const [
      HomeSection(title: 'Archive picks', tracks: _catalogue),
    ];
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final matches = _catalogue
        .where((track) =>
            track.title.toLowerCase().contains(needle) ||
            track.artist.toLowerCase().contains(needle))
        .toList();
    return [
      if (matches.isNotEmpty) SearchGroup(title: 'Archive picks', tracks: matches),
    ];
  }

  // If your stream URLs expire, override resolve():
  //
  // @override
  // Future<Track> resolve(Track track) async {
  //   final response = await _client.get(Uri.parse('https://example.com/api/stream/${track.id}'));
  //   final freshUrl = jsonDecode(response.body)['url'] as String;
  //   return track.copyWith(uri: freshUrl);
  // }

  @override
  void dispose() {
    _client.close();
  }
}
