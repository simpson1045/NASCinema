/// One episode in a run that plays by itself.
class RunEpisode<T> {
  RunEpisode({required this.fileId, required this.title, this.info});

  final int fileId;
  final String title;

  /// Whatever the player needs to start it again.
  final T? info;

  /// Filled in when it ends, to mark it watched later on.
  double duration = 0;
  String? subtitle;
}

/// Falling asleep to a show (Matt, 2026-12-30: five episodes played by
/// themselves overnight and were all marked watched). Episodes keep rolling,
/// but once [limit] of them have gone by without a single button press, the
/// next ones don't count: nothing about them is saved until someone's back.
class AwakeTracker<T> {
  AwakeTracker();
  AwakeTracker._(this._run, this.touchedAt);

  /// Episodes that count without a press: the one it was pressed in, and two
  /// more. Three 22-minute episodes in a row without touching anything is a
  /// normal evening.
  static const limit = 3;

  List<RunEpisode<T>> _run = const [];
  double touchedAt = 0;

  /// How things stood when a press ended a stretch without one: pressing
  /// pause before closing must not forget where they dozed off.
  AwakeTracker<T>? _before;

  /// A button was pressed, [at] seconds into [now]: someone's here.
  void touched(RunEpisode<T> now, double at) {
    if (alone) _before = AwakeTracker._(_run, touchedAt);
    _run = [now];
    touchedAt = at;
  }

  /// They're clearly watching again: forget the stretch before.
  void settled() => _before = null;

  /// [next] started by itself.
  void rolled(RunEpisode<T> next) {
    _run = [..._run, next];
    _before = null;
  }

  /// At least one episode started since the last press.
  bool get alone => _run.length > 1;
  bool get dozing => _run.length > limit;

  /// The stretch to ask about when they close the player, if there is one.
  AwakeTracker<T>? get closing => alone ? this : _before;

  RunEpisode<T> get current => _run.last;
  RunEpisode<T> get lastTouched => _run.first;
  RunEpisode<T> get firstUncounted => _run[limit];

  /// Saved after the last press, though maybe nobody was awake.
  Iterable<RunEpisode<T>> get countedAfterTouch => _run.take(limit).skip(1);

  /// Finished without counting (not the one playing now).
  Iterable<RunEpisode<T>> get skipped => _run.take(_run.length - 1).skip(limit);
}
