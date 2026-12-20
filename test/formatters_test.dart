import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/core/utils/formatters.dart';

void main() {
  group('formatClock', () {
    test('formats short and long durations', () {
      expect(formatClock(null), '0:00');
      expect(formatClock(const Duration(seconds: -5)), '0:00');
      expect(formatClock(Duration.zero), '0:00');
      expect(formatClock(const Duration(seconds: 9)), '0:09');
      expect(formatClock(const Duration(minutes: 3, seconds: 7)), '3:07');
      expect(formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
      expect(formatClock(const Duration(minutes: 2), forceHours: true), '0:02:00');
    });
  });

  test('formatRemaining counts down and never goes below zero', () {
    expect(formatRemaining(const Duration(seconds: 10), const Duration(seconds: 40)), '-0:30');
    expect(formatRemaining(const Duration(seconds: 50), const Duration(seconds: 40)), '-0:00');
  });

  test('greetingForHour covers the day', () {
    expect(greetingForHour(7), 'Good morning');
    expect(greetingForHour(13), 'Good afternoon');
    expect(greetingForHour(19), 'Good evening');
    expect(greetingForHour(23), 'Good night');
    expect(greetingForHour(2), 'Good night');
  });

  test('formatBytes picks a sensible unit', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(2048), '2.0 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatBytes(3 * 1024 * 1024 * 1024), '3.00 GB');
  });

  group('cleanTrackTitle', () {
    test('removes bracketed noise and featuring credits', () {
      expect(cleanTrackTitle('Believer (Official Video)'), 'Believer');
      expect(cleanTrackTitle('Song [Remastered 2011]'), 'Song');
      expect(cleanTrackTitle('Tune feat. Someone'), 'Tune');
      expect(cleanTrackTitle('Tune ft. Someone'), 'Tune');
    });

    test('keeps meaningful parts of a title', () {
      expect(cleanTrackTitle('Stairway to Heaven'), 'Stairway to Heaven');
      expect(cleanTrackTitle('Part I - The Beginning'), 'Part I - The Beginning');
    });

    test('strips common suffix noise after a dash', () {
      expect(cleanTrackTitle('Song - Radio Edit'), 'Song');
      expect(cleanTrackTitle('Song - Official Audio'), 'Song');
    });
  });

  test('cleanArtistForLyrics removes channel suffixes', () {
    expect(cleanArtistForLyrics('Some Artist - Topic'), 'Some Artist');
    expect(cleanArtistForLyrics('Some Artist VEVO'), 'Some Artist');
    expect(cleanArtistForLyrics('Some Artist (Official)'), 'Some Artist');
  });

  group('guessTrackFromFileName', () {
    test('splits artist and title', () {
      final guess = guessTrackFromFileName('Daft Punk - Instant Crush.mp3');
      expect(guess.artist, 'Daft Punk');
      expect(guess.title, 'Instant Crush');
    });

    test('uses the whole name when there is no separator', () {
      final guess = guessTrackFromFileName('my_song_title.flac');
      expect(guess.artist, '');
      expect(guess.title, 'my song title');
    });
  });
}
