import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/playback/play_queue.dart';

void main() {
  group('PlayOrder (linear)', () {
    test('walks forward and stops at the end when repeat is off', () {
      final order = PlayOrder(length: 3, current: 0);
      expect(order.currentIndex, 0);
      expect(order.nextIndex(RepeatMode.off), 1);
      order.setCurrent(1);
      expect(order.nextIndex(RepeatMode.off), 2);
      order.setCurrent(2);
      expect(order.nextIndex(RepeatMode.off), isNull);
      expect(order.previousIndex(RepeatMode.off), 1);
    });

    test('wraps around when repeating all', () {
      final order = PlayOrder(length: 3, current: 2);
      expect(order.nextIndex(RepeatMode.all), 0);
      expect(order.previousIndex(RepeatMode.all), 1);
      order.setCurrent(0);
      expect(order.previousIndex(RepeatMode.all), 2);
    });

    test('repeat one returns the current track only on automatic advance', () {
      final order = PlayOrder(length: 2, current: 1);
      expect(order.nextIndex(RepeatMode.one, automatic: true), 1);
      // Manually pressing next still moves on (and wraps at the end).
      expect(order.nextIndex(RepeatMode.one), 0);
      expect(order.nextIndex(RepeatMode.one, automatic: false), 0);
    });

    test('starts at the requested track', () {
      final order = PlayOrder(length: 5, current: 3);
      expect(order.currentIndex, 3);
      expect(order.nextIndex(RepeatMode.off), 4);
      expect(order.previousIndex(RepeatMode.off), 2);
    });

    test('empty queue has no next or previous', () {
      final order = PlayOrder(length: 0);
      expect(order.isEmpty, isTrue);
      expect(order.nextIndex(RepeatMode.all), isNull);
      expect(order.previousIndex(RepeatMode.all), isNull);
    });
  });

  group('PlayOrder (shuffle)', () {
    test('starts at the current track and visits every track once', () {
      final order = PlayOrder(length: 8, current: 3, shuffle: true, random: Random(7));
      expect(order.currentIndex, 3);
      expect(order.orderedIndices.first, 3);
      expect(order.orderedIndices.toSet(), {0, 1, 2, 3, 4, 5, 6, 7});
      expect(order.orderedIndices.length, 8);
    });

    test('walks the shuffled order in sequence', () {
      final order = PlayOrder(length: 5, current: 0, shuffle: true, random: Random(42));
      final visited = <int>[order.currentIndex];
      int? next;
      while ((next = order.nextIndex(RepeatMode.off)) != null) {
        order.setCurrent(next!);
        visited.add(next);
      }
      expect(visited, order.orderedIndices);
      expect(visited.toSet(), {0, 1, 2, 3, 4});
    });

    test('toggling shuffle keeps the current track first, toggling back restores order', () {
      final order = PlayOrder(length: 6, current: 4);
      order.setShuffle(true);
      expect(order.currentIndex, 4);
      expect(order.orderedIndices.first, 4);
      order.setShuffle(false);
      expect(order.currentIndex, 4);
      expect(order.orderedIndices, [0, 1, 2, 3, 4, 5]);
    });
  });

  group('PlayOrder (queue edits)', () {
    test('insertNext places a new track right after the current one', () {
      final order = PlayOrder(length: 3, current: 1);
      order.insertNext(3);
      expect(order.orderedIndices, [0, 1, 3, 2]);
      expect(order.nextIndex(RepeatMode.off), 3);
    });

    test('append puts a new track at the end', () {
      final order = PlayOrder(length: 2, current: 0);
      order.append(2);
      expect(order.orderedIndices, [0, 1, 2]);
      order.setCurrent(1);
      expect(order.nextIndex(RepeatMode.off), 2);
    });

    test('insertNext on an empty queue makes the new track current', () {
      final order = PlayOrder(length: 0);
      order.insertNext(0);
      expect(order.currentIndex, 0);
      expect(order.nextIndex(RepeatMode.off), isNull);
    });

    test('setCurrent rejects indices outside the queue', () {
      final order = PlayOrder(length: 2);
      expect(() => order.setCurrent(5), throwsArgumentError);
    });
  });
}
