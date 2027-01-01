/// mpv can get stuck dropping about one film frame every second, for good:
/// measured on the TV on 2027-01-01 after an 86-minute pause (14 in 15 s,
/// nothing wrong with the decoder, the sound or the network). Pausing doesn't
/// cure it, a fresh mpv does. This recognizes it from the running total.
class StuckDrops {
  static const _seconds = 12, _bad = 9;

  final _last = <bool>[];
  int? _total;

  /// The total so far, once a second while the film just plays. True = stuck:
  /// nearly every one of the last seconds dropped something. (A busy moment
  /// drops a lot at once, and then stops.)
  bool add(int total) {
    final before = _total;
    _total = total;
    if (before == null || total < before) return false; // the first look, or a new file
    _last.add(total > before);
    if (_last.length > _seconds) _last.removeAt(0);
    return _last.length == _seconds && _last.where((d) => d).length >= _bad;
  }

  /// Paused, skipped, something drawn over it: start counting again.
  void reset() {
    _last.clear();
    _total = null;
  }
}
