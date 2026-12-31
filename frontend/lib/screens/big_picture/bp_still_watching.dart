import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/gamepad/pad_dispatch.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pad_hints.dart';

enum StillWatching { keepGoing, firstUncounted, lastTouched }

/// Somebody's back after episodes rolled on by themselves for a while: where
/// to pick up? The movie waits, paused, behind it. B (null) = stop watching.
class BpStillWatching extends StatefulWidget {
  const BpStillWatching({
    super.key,
    required this.now,
    required this.nowAt,
    required this.uncounted,
    required this.touched,
    required this.touchedAt,
    this.backdropUrl,
  });

  /// Titles as the player shows them: "Show · S5E22 · Jake & Amy".
  final String now, uncounted, touched;
  final double nowAt, touchedAt;
  final String? backdropUrl;

  @override
  State<BpStillWatching> createState() => _BpStillWatchingState();
}

class _BpStillWatchingState extends State<BpStillWatching> {
  final _focus = FocusNode(debugLabel: 'still-watching');
  int _at = 0;

  late final _options = [
    (StillWatching.keepGoing, Icons.play_arrow_rounded, 'Keep going', _spot(widget.now, widget.nowAt)),
    (
      StillWatching.firstUncounted,
      Icons.replay_rounded,
      widget.uncounted == widget.now ? 'Start this one over' : 'Go back to where it stopped counting',
      _spot(widget.uncounted, 0)
    ),
    (
      StillWatching.lastTouched,
      Icons.history_rounded,
      'Go back to when you last pressed a button',
      _spot(widget.touched, widget.touchedAt)
    ),
  ];

  /// Without the show's name: it's the same one all along.
  static String _short(String title) {
    final parts = title.split(' · ');
    return parts.length > 1 ? parts.skip(1).join(' · ') : title;
  }

  static String _spot(String title, double at) {
    final s = at.floor();
    return '${_short(title)}, ${s < 5 ? 'from the start' : 'at ${s ~/ 60}:${'${s % 60}'.padLeft(2, '0')}'}';
  }

  @override
  void initState() {
    super.initState();
    PadDispatch.add(_onPad);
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
        Navigator.of(context).pop(_options[_at].$1);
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
          if (widget.backdropUrl != null)
            Opacity(
              opacity: 0.22,
              child: Image.network(widget.backdropUrl!,
                  fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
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
                              const Text('Still watching?',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 76, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 18),
                              SizedBox(
                                width: 1300,
                                child: Text(
                                    'Nobody has pressed a button for a while, so nothing from '
                                    '${_short(widget.uncounted)} on is marked as watched.',
                                    style: const TextStyle(
                                        color: Color(0xFFC9CFEA), fontSize: 32, height: 1.4)),
                              ),
                              const SizedBox(height: 56),
                              for (final (i, o) in _options.indexed) _option(i, o.$2, o.$3, o.$4),
                            ],
                          ),
                        ),
                      ),
                      const PadHints([
                        (PadGlyph.dpadVertical, 'Move'),
                        (PadGlyph.a, 'Choose'),
                        (PadGlyph.b, 'Stop watching'),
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
      onTap: () => Navigator.of(context).pop(_options[i].$1),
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
