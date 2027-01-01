import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/gamepad/pad_dispatch.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pad_hints.dart';

enum StillWatching { keepGoing, firstUncounted, lastTouched }

/// The spot they chose, whether to stop there instead of playing on, and
/// whether to leave NASCinema altogether.
typedef StillWatchingChoice = ({StillWatching spot, bool close, bool quit});

/// Somebody's back after episodes rolled on by themselves for a while: where
/// to pick up? The movie waits, paused, behind it. A plays from there, X keeps
/// that spot for next time and quits the app: off to bed. B (null) = back to
/// the menu, change nothing.
///
/// [closing]: they pressed B to leave, so A keeps the spot and goes to the
/// menu, and the last press comes first (it's where they dozed off).
class BpStillWatching extends StatefulWidget {
  const BpStillWatching({
    super.key,
    required this.now,
    required this.nowAt,
    this.uncounted,
    this.closing = false,
    required this.touched,
    required this.touchedAt,
    this.nowPicture,
    this.uncountedPicture,
    this.touchedPicture,
  });

  /// Titles as the player shows them: "Show · S5E22 · Jake & Amy".
  final String now, touched;

  /// The first one that doesn't count; null while they all still do.
  final String? uncounted;
  final bool closing;
  final double nowAt, touchedAt;

  /// Each episode's own picture: the background follows the choice.
  final String? nowPicture, uncountedPicture, touchedPicture;

  @override
  State<BpStillWatching> createState() => _BpStillWatchingState();
}

class _BpStillWatchingState extends State<BpStillWatching> {
  final _focus = FocusNode(debugLabel: 'still-watching');
  int _at = 0;

  late final _options = [
    if (widget.closing) _lastPress,
    (
      StillWatching.keepGoing,
      widget.closing ? Icons.bookmark_outline_rounded : Icons.play_arrow_rounded,
      widget.closing ? 'Right here' : 'Keep going',
      _spot(widget.now, widget.nowAt)
    ),
    if (widget.uncounted case final first?)
      (
        StillWatching.firstUncounted,
        Icons.replay_rounded,
        widget.closing
            ? 'Where it stopped counting'
            : first == widget.now
                ? 'Start this one over'
                : 'Go back to where it stopped counting',
        _spot(first, 0)
      ),
    if (!widget.closing) _lastPress,
  ];

  late final _lastPress = (
    StillWatching.lastTouched,
    Icons.history_rounded,
    widget.closing
        ? 'When you last pressed a button'
        : 'Go back to when you last pressed a button',
    _spot(widget.touched, widget.touchedAt)
  );

  void _choose({bool quit = false}) => Navigator.of(context).pop<StillWatchingChoice>(
      (spot: _options[_at].$1, close: quit || widget.closing, quit: quit));

  /// Without the show's name, unless another one came on meanwhile.
  String _short(String title) {
    final parts = title.split(' · ');
    return parts.length > 1 && _oneShow ? parts.skip(1).join(' · ') : title;
  }

  late final _oneShow =
      {for (final t in [widget.now, widget.touched, ?widget.uncounted]) t.split(' · ').first}.length == 1;

  String _spot(String title, double at) {
    final s = at.floor();
    return '${_short(title)}, ${s < 5 ? 'from the start' : 'at ${s ~/ 60}:${'${s % 60}'.padLeft(2, '0')}'}';
  }

  @override
  void initState() {
    super.initState();
    PadDispatch.add(_onPad);
  }

  String? _picture(StillWatching spot) => switch (spot) {
        StillWatching.keepGoing => widget.nowPicture,
        StillWatching.firstUncounted => widget.uncountedPicture,
        StillWatching.lastTouched => widget.touchedPicture,
      };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // All of them now, so that moving up and down never shows an empty one.
    for (final url in {widget.nowPicture, widget.uncountedPicture, widget.touchedPicture}) {
      if (url != null) unawaited(precacheImage(NetworkImage(url), context, onError: (_, _) {}));
    }
  }

  @override
  void dispose() {
    PadDispatch.remove(_onPad);
    _focus.dispose();
    super.dispose();
  }

  bool _onPad(PadButton b) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return true; // on its way out
    switch (b) {
      case PadButton.up:
        setState(() => _at = (_at - 1) % _options.length);
      case PadButton.down:
        setState(() => _at = (_at + 1) % _options.length);
      case PadButton.a:
        _choose();
      case PadButton.x:
        _choose(quit: true);
      case PadButton.b:
        Navigator.of(context).pop();
      default:
        break;
    }
    return true;
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.handled;
    final b = {
      LogicalKeyboardKey.arrowUp: PadButton.up,
      LogicalKeyboardKey.arrowDown: PadButton.down,
      LogicalKeyboardKey.enter: PadButton.a,
      LogicalKeyboardKey.keyX: PadButton.x,
      LogicalKeyboardKey.escape: PadButton.b,
    }[e.logicalKey];
    if (b != null) _onPad(b);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NasColors.bg,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Stack(fit: StackFit.expand, children: [
          Opacity(
            opacity: 0.22,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              layoutBuilder: (now, before) =>
                  Stack(fit: StackFit.expand, children: [...before, ?now]),
              child: switch (_picture(_options[_at].$1)) {
                final url? => Image.network(url,
                    key: ValueKey(url),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink()),
                null => const SizedBox.shrink(),
              },
            ),
          ),
          Center(
            child: FittedBox(
              child: SizedBox(
                width: 1920,
                height: 1080,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(110, 110, 110, 60),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.closing ? 'Where should it pick up next time?' : 'Still watching?',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 76, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 18),
                              SizedBox(
                                width: 1300,
                                child: Text(
                                    widget.uncounted == null
                                        ? 'A whole episode or more went by without a button press.'
                                        : 'Nobody has pressed a button for a while, so nothing from '
                                            '${_short(widget.uncounted!)} on is marked as watched.',
                                    style: const TextStyle(
                                        color: Color(0xFFC9CFEA), fontSize: 32, height: 1.4)),
                              ),
                              const SizedBox(height: 56),
                              for (final (i, o) in _options.indexed) _option(i, o.$2, o.$3, o.$4),
                            ],
                          ),
                        ),
                      ),
                      PadHints(widget.closing
                          ? const [
                              (PadGlyph.dpadVertical, 'Move'),
                              (PadGlyph.a, 'Save and go to the menu'),
                              (PadGlyph.x, 'Save and quit NASCinema'),
                              (PadGlyph.b, 'Menu, change nothing'),
                            ]
                          : const [
                              (PadGlyph.dpadVertical, 'Move'),
                              (PadGlyph.a, 'Play from there'),
                              (PadGlyph.x, 'Save that spot and quit NASCinema'),
                              (PadGlyph.b, 'Menu, change nothing'),
                            ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _option(int i, IconData icon, String title, String where) {
    final on = i == _at;
    return GestureDetector(
      onTap: () {
        _at = i;
        _choose();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 1300,
        margin: const EdgeInsets.only(bottom: 22),
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
        decoration: BoxDecoration(
          color: on ? Colors.white : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Icon(icon, size: 56, color: on ? NasColors.bg : NasColors.amber),
          const SizedBox(width: 30),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                      color: on ? NasColors.bg : Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(where,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: on ? NasColors.bg.withValues(alpha: 0.75) : NasColors.muted,
                      fontSize: 27,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}
