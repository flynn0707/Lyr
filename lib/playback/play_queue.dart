import 'dart:math';

enum RepeatMode { off, all, one }

/// Pure queue-ordering logic for the player: linear or shuffled order,
/// repeat modes and inserting upcoming tracks. All indices refer to positions
/// in the flat track list held by the audio handler; this class only decides
/// which index comes next and has no Flutter or audio dependencies, so it is
/// easy to unit test.
class PlayOrder {
  PlayOrder._(this._order, this._pos, this._shuffle, this._random);

  factory PlayOrder({
    required int length,
    int current = 0,
    bool shuffle = false,
    Random? random,
  }) {
    if (length < 0) throw ArgumentError.value(length, 'length', 'must not be negative');
    final rng = random ?? Random();
    if (length == 0) return PlayOrder._([], 0, shuffle, rng);
    final start = current.clamp(0, length - 1);
    if (shuffle) {
      final rest = [
        for (var i = 0; i < length; i++)
          if (i != start) i,
      ]..shuffle(rng);
      return PlayOrder._([start, ...rest], 0, true, rng);
    }
    return PlayOrder._([for (var i = 0; i < length; i++) i], start, false, rng);
  }

  final List<int> _order;
  final Random _random;
  int _pos;
  bool _shuffle;

  int get length => _order.length;
  bool get isEmpty => _order.isEmpty;
  bool get shuffle => _shuffle;

  /// The order in which tracks will play, as indices into the track list.
  List<int> get orderedIndices => List.unmodifiable(_order);

  /// Index (into the track list) of the track that is playing now.
  int get currentIndex => _order[_pos];

  /// Position of the current track inside [orderedIndices].
  int get position => _pos;

  /// The index that will play after the current one, or null when the queue
  /// is finished. With [automatic] true (the current track ended by itself),
  /// repeat-one returns the current track; otherwise returning null means
  /// "stop".
  int? nextIndex(RepeatMode repeat, {bool automatic = false}) {
    if (_order.isEmpty) return null;
    if (_pos + 1 < _order.length) return _order[_pos + 1];
    if (repeat == RepeatMode.one && automatic) return currentIndex;
    if (repeat == RepeatMode.all || repeat == RepeatMode.one) return _order.first;
    return null;
  }

  /// The previous track, wrapping around only when repeating.
  int? previousIndex(RepeatMode repeat) {
    if (_order.isEmpty) return null;
    if (_pos > 0) return _order[_pos - 1];
    if (repeat == RepeatMode.all || repeat == RepeatMode.one) return _order.last;
    return null;
  }

  /// Makes [trackIndex] the current track.
  void setCurrent(int trackIndex) {
    final found = _order.indexOf(trackIndex);
    if (found < 0) throw ArgumentError.value(trackIndex, 'trackIndex', 'is not in the queue');
    _pos = found;
  }

  /// Turns shuffle on or off while keeping the current track playing.
  void setShuffle(bool enabled) {
    if (enabled == _shuffle || _order.isEmpty) return;
    final current = currentIndex;
    final length = _order.length;
    if (enabled) {
      final rest = [
        for (final index in _order)
          if (index != current) index,
      ]..shuffle(_random);
      _order
        ..clear()
        ..add(current)
        ..addAll(rest);
      _pos = 0;
    } else {
      _order
        ..clear()
        ..addAll([for (var i = 0; i < length; i++) i]);
      _pos = current;
    }
    _shuffle = enabled;
  }

  /// Inserts a newly appended track ([newIndex]) right after the current one.
  void insertNext(int newIndex) {
    if (_order.isEmpty) {
      _order.add(newIndex);
      _pos = 0;
      return;
    }
    _order.insert(_pos + 1, newIndex);
  }

  /// Adds a newly appended track ([newIndex]) to the end of the queue.
  void append(int newIndex) {
    _order.add(newIndex);
  }
}
