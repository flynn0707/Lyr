import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/core/utils/lrc_parser.dart';
import 'package:lyr/models/lyrics.dart';

void main() {
  group('parseLyrics', () {
    test('parses synced lines and sorts them by time', () {
      final lyrics = parseLyrics('''
[00:12.50] Second line
[00:10.00] First line
[00:20.250] Third line
''', source: 'test');
      expect(lyrics.hasSynced, isTrue);
      expect(lyrics.synced.map((line) => line.text).toList(),
          ['First line', 'Second line', 'Third line']);
      expect(lyrics.synced[0].time, const Duration(seconds: 10));
      expect(lyrics.synced[1].time, const Duration(seconds: 12, milliseconds: 500));
      expect(lyrics.synced[2].time, const Duration(seconds: 20, milliseconds: 250));
      expect(lyrics.source, 'test');
    });

    test('supports repeated timestamps on a single line', () {
      final lyrics = parseLyrics('[00:05.00][00:30.00] Chorus line');
      expect(lyrics.synced.length, 2);
      expect(lyrics.synced[0].text, 'Chorus line');
      expect(lyrics.synced[1].time, const Duration(seconds: 30));
    });

    test('strips metadata, inline word timings and empty lines', () {
      final lyrics = parseLyrics('''
[ar:Some Artist]
[ti:Some Title]
[00:01.00]
[00:02.00]<00:02.00>Hello <00:02.50>world
''');
      expect(lyrics.synced.length, 1);
      expect(lyrics.synced.single.text, 'Hello world');
    });

    test('applies the offset tag', () {
      final lyrics = parseLyrics('[offset:500]\n[00:10.00] Shifted');
      expect(lyrics.synced.single.time, const Duration(milliseconds: 9500));
    });

    test('never produces negative timestamps', () {
      final lyrics = parseLyrics('[offset:9000]\n[00:01.00] Early');
      expect(lyrics.synced.single.time, Duration.zero);
    });

    test('falls back to plain text when there are no timestamps', () {
      final lyrics = parseLyrics('First line\n\nSecond line\r\nThird line');
      expect(lyrics.hasSynced, isFalse);
      expect(lyrics.plain, 'First line\nSecond line\nThird line');
      expect(lyrics.isEmpty, isFalse);
    });

    test('empty input gives empty lyrics', () {
      final lyrics = parseLyrics('   \n\n');
      expect(lyrics.isEmpty, isTrue);
    });

    test('handles a 1-digit and 3-digit fraction', () {
      final lyrics = parseLyrics('[00:01.5] a\n[00:02.123] b');
      expect(lyrics.synced[0].time, const Duration(milliseconds: 1500));
      expect(lyrics.synced[1].time, const Duration(milliseconds: 2123));
    });
  });

  group('activeLyricIndex', () {
    const lines = [
      LyricLine(time: Duration(seconds: 5), text: 'a'),
      LyricLine(time: Duration(seconds: 10), text: 'b'),
      LyricLine(time: Duration(seconds: 15), text: 'c'),
    ];

    test('returns -1 before the first line', () {
      expect(activeLyricIndex(lines, const Duration(seconds: 2)), -1);
    });

    test('returns the last line at or before the position', () {
      expect(activeLyricIndex(lines, const Duration(seconds: 5)), 0);
      expect(activeLyricIndex(lines, const Duration(seconds: 9, milliseconds: 999)), 0);
      expect(activeLyricIndex(lines, const Duration(seconds: 10)), 1);
      expect(activeLyricIndex(lines, const Duration(minutes: 5)), 2);
    });

    test('handles an empty list', () {
      expect(activeLyricIndex(const [], const Duration(seconds: 1)), -1);
    });
  });
}
