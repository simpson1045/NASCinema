import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../services/gamepad/pad_dispatch.dart';
import '../theme/app_theme.dart';
import '../widgets/pad_hints.dart';

enum _Mode { signIn, invite, setup }

enum _Field { code, username, password }

/// Shift: once = the next letter only, lock = until it's turned off.
enum _Shift { off, once, lock }

/// Sign in, make the first account on a new server, or make your own account
/// with an invite code. [couch] draws it for the TV, with its own keyboard for
/// the controller; otherwise it's an ordinary form.
class SignInScreen extends StatefulWidget {
  const SignInScreen(
      {super.key, required this.couch, required this.onDone, required this.onBack});

  final bool couch;
  final VoidCallback onDone;

  /// Back to the server address.
  final VoidCallback onBack;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _text = {for (final f in _Field.values) f: TextEditingController()};
  final _nodes = {for (final f in _Field.values) f: FocusNode()};
  final _couchFocus = FocusNode(debugLabel: 'sign-in');

  late _Mode _mode = Auth.instance.state == AuthState.setup ? _Mode.setup : _Mode.signIn;
  late _Field _field = _fields.first;
  bool _busy = false;
  bool _show = false; // the password, in plain letters
  String? _error;

  // The couch keyboard.
  _Shift _shift = _Shift.off;
  StreamSubscription<bool>? _stick;
  bool _symbols = false;
  int _row = 1, _col = 0;
  bool _typing = false; // the last key came from a real keyboard

  static const _letters = ['1234567890', 'qwertyuiop', 'asdfghjkl-', 'zxcvbnm._@'];
  // What Shift makes of the number row, as on a real keyboard.
  static const _shifted = r'!@#$%^&*()';
  static const _signs = ['1234567890', r'!@#$%^&*()', "-_=+[]{};:", r"""'",.<>/?\|`~"""];
  static const _actions = ['SHIFT', 'SIGNS', 'SPACE', 'DELETE', 'SHOW'];

  List<_Field> get _fields => _mode == _Mode.invite
      ? const [_Field.code, _Field.username, _Field.password]
      : const [_Field.username, _Field.password];

  List<String> get _buttons => [
        'GO',
        if (_mode == _Mode.signIn) 'INVITE',
        if (_mode == _Mode.invite) 'SIGNIN',
      ];

  /// Keyboard rows, top to bottom: four of characters, the actions, the buttons.
  List<List<String>> get _rows => [
        if (_symbols)
          for (final r in _signs) r.split('')
        else
          for (final (i, r) in _letters.indexed)
            if (i == 0 && _shift == _Shift.once)
              _shifted.split('')
            else
              [for (final c in r.split('')) _shift == _Shift.off ? c : c.toUpperCase()],
        _actions,
        _buttons,
      ];

  @override
  void initState() {
    super.initState();
    if (widget.couch) {
      PadDispatch.add(_onPad);
      _stick = PadDispatch.leftClick.listen((long) => setState(() => _shift = long
          ? (_shift == _Shift.lock ? _Shift.off : _Shift.lock)
          : (_shift == _Shift.off ? _Shift.once : _Shift.off)));
    }
  }

  @override
  void dispose() {
    if (widget.couch) PadDispatch.remove(_onPad);
    _stick?.cancel();
    for (final c in _text.values) {
      c.dispose();
    }
    for (final n in _nodes.values) {
      n.dispose();
    }
    _couchFocus.dispose();
    super.dispose();
  }

  // --- doing it ------------------------------------------------------------------

  void _setMode(_Mode m) {
    setState(() {
      _mode = m;
      _error = null;
      _field = _fields.first;
      _row = 1;
      _col = 0;
    });
  }

  Future<void> _go() async {
    if (_busy) return;
    final empty = _fields.where((f) => _text[f]!.text.trim().isEmpty).firstOrNull;
    if (empty != null) {
      setState(() => _field = empty);
      if (!widget.couch) _nodes[empty]!.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final name = _text[_Field.username]!.text, pw = _text[_Field.password]!.text;
    final a = Auth.instance;
    final error = await switch (_mode) {
      _Mode.signIn => a.signIn(name, pw),
      _Mode.setup => a.setUp(name, pw),
      _Mode.invite => a.redeem(_text[_Field.code]!.text, name, pw),
    };
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null) widget.onDone();
  }

  String get _title => switch (_mode) {
        _Mode.signIn => 'Sign in',
        _Mode.invite => 'Make your account',
        _Mode.setup => 'Welcome',
      };

  String get _note => switch (_mode) {
        _Mode.signIn => Auth.instance.expired ? 'This session ended. Sign in again.' : '',
        _Mode.invite => 'Enter your invite code, then pick a username and password.',
        _Mode.setup => 'This server is new. Make the first account; it runs the server.',
      };

  String get _goLabel => _mode == _Mode.signIn ? 'Sign in' : 'Create account';

  static String _label(_Field f) => switch (f) {
        _Field.code => 'Invite code',
        _Field.username => 'Username',
        _Field.password => 'Password',
      };

  // --- the couch keyboard -----------------------------------------------------------

  void _type(String s) {
    final c = _text[_field]!;
    c.text += s;
    setState(() => _error = null);
  }

  void _press(String k) {
    switch (k) {
      case 'SHIFT':
        // With A there's no long press: again for Caps Lock, again for off.
        setState(() => _shift = _Shift.values[(_shift.index + 1) % _Shift.values.length]);
      case 'SIGNS':
        setState(() => _symbols = !_symbols);
      case 'SPACE':
        _type(' ');
      case 'DELETE':
        final c = _text[_field]!;
        if (c.text.isNotEmpty) {
          setState(() => c.text = c.text.characters.skipLast(1).string);
        }
      case 'SHOW':
        setState(() => _show = !_show);
      case 'GO':
        _go();
      case 'INVITE':
        _setMode(_Mode.invite);
      case 'SIGNIN':
        _setMode(_Mode.signIn);
      default:
        _type(k);
        if (_shift == _Shift.once) setState(() => _shift = _Shift.off);
    }
  }

  void _switchField(int by) {
    final i = (_fields.indexOf(_field) + by).clamp(0, _fields.length - 1);
    setState(() => _field = _fields[i]);
  }

  /// Next field, or sign in from the last one.
  void _next() => _field == _fields.last ? _go() : _switchField(1);

  void _move(int dx, int dy) {
    final rows = _rows;
    setState(() {
      if (dy != 0) {
        final to = (_row + dy).clamp(0, rows.length - 1);
        // Keep the place on the screen, not the number: rows differ in length.
        final at = (_col + .5) / rows[_row].length;
        _col = (at * rows[to].length).floor().clamp(0, rows[to].length - 1);
        _row = to;
      } else {
        _col = (_col + dx) % rows[_row].length; // off one side, back on the other
      }
    });
  }

  bool _onPad(PadButton b) {
    if (_busy) return true;
    _typing = false;
    switch (b) {
      case PadButton.up:
        _move(0, -1);
      case PadButton.down:
        _move(0, 1);
      case PadButton.left:
        _move(-1, 0);
      case PadButton.right:
        _move(1, 0);
      case PadButton.a:
        _press(_rows[_row][_col]);
      case PadButton.x:
        _press('DELETE');
      case PadButton.y:
        _press('SIGNS');
      case PadButton.lb:
        _switchField(-1);
      case PadButton.rb:
        _switchField(1);
      case PadButton.start:
        _next();
      case PadButton.b:
        _mode == _Mode.invite ? _setMode(_Mode.signIn) : widget.onBack();
      default:
        break;
    }
    return true;
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (_busy) return KeyEventResult.handled;
    final k = e.logicalKey;
    final arrows = {
      LogicalKeyboardKey.arrowUp: PadButton.up,
      LogicalKeyboardKey.arrowDown: PadButton.down,
      LogicalKeyboardKey.arrowLeft: PadButton.left,
      LogicalKeyboardKey.arrowRight: PadButton.right,
      LogicalKeyboardKey.escape: PadButton.b,
    };
    if (arrows[k] case final b?) {
      _onPad(b);
    } else if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      // After typing on a real keyboard, Enter means "next", not the lit key.
      _typing ? _next() : _press(_rows[_row][_col]);
    } else if (k == LogicalKeyboardKey.tab) {
      _switchField(HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
    } else if (k == LogicalKeyboardKey.backspace) {
      _typing = true;
      _press('DELETE');
    } else {
      final ch = e.character;
      if (ch == null || ch.isEmpty || ch.codeUnitAt(0) < 32 ||
          HardwareKeyboard.instance.isControlPressed) {
        return KeyEventResult.ignored;
      }
      _typing = true;
      _type(ch);
    }
    return KeyEventResult.handled;
  }

  // --- drawing -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => widget.couch ? _couch() : _form();

  Widget _brand(double size) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.movie_outlined, color: NasColors.amber, size: size * 1.15),
          SizedBox(width: size * .3),
          Text.rich(
            const TextSpan(children: [
              TextSpan(text: 'NAS'),
              TextSpan(text: 'Cinema', style: TextStyle(color: NasColors.amber)),
            ]),
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: NasColors.text),
          ),
        ],
      );

  Widget _form() {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: _brand(30)),
                  const SizedBox(height: 28),
                  Text(_title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  if (_note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(_note, style: const TextStyle(color: NasColors.muted, fontSize: 14)),
                  ],
                  const SizedBox(height: 18),
                  for (final f in _fields) ...[
                    TextField(
                      key: ValueKey(f),
                      controller: _text[f],
                      focusNode: _nodes[f],
                      autofocus: f == _fields.first,
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: f == _Field.password && !_show,
                      textInputAction:
                          f == _fields.last ? TextInputAction.done : TextInputAction.next,
                      autofillHints: switch (f) {
                        _Field.code => null,
                        _Field.username => const [AutofillHints.username],
                        _Field.password => [
                            _mode == _Mode.signIn
                                ? AutofillHints.password
                                : AutofillHints.newPassword
                          ],
                      },
                      onSubmitted: f == _fields.last ? (_) => _go() : null,
                      decoration: InputDecoration(
                        labelText: _label(f),
                        labelStyle: const TextStyle(color: NasColors.muted),
                        suffixIcon: f != _Field.password
                            ? null
                            : IconButton(
                                tooltip: _show ? 'Hide password' : 'Show password',
                                onPressed: () => setState(() => _show = !_show),
                                icon: Icon(
                                    _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                    color: NasColors.muted),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!, style: const TextStyle(color: NasColors.bad, fontSize: 14)),
                    ),
                  ElevatedButton(
                    onPressed: _busy ? null : _go,
                    child: Text(_busy ? 'One moment…' : _goLabel),
                  ),
                  const SizedBox(height: 8),
                  if (_mode == _Mode.signIn)
                    TextButton(
                        onPressed: () => _setMode(_Mode.invite),
                        child: const Text('I have an invite code')),
                  if (_mode == _Mode.invite)
                    TextButton(
                        onPressed: () => _setMode(_Mode.signIn),
                        child: const Text('I already have an account')),
                  TextButton(
                    onPressed: widget.onBack,
                    child: const Text('Use a different server',
                        style: TextStyle(color: NasColors.muted)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _couch() {
    return Scaffold(
      backgroundColor: NasColors.bg,
      body: Focus(
        focusNode: _couchFocus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: 1920,
              height: 1080,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(110, 80, 110, 60),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _brand(44),
                    Expanded(
                      child: Row(
                        children: [
                          SizedBox(width: 620, child: _couchFields()),
                          const SizedBox(width: 90),
                          Expanded(child: _keyboard()),
                        ],
                      ),
                    ),
                    PadHints([
                      const (PadGlyph.a, 'Type'),
                      const (PadGlyph.x, 'Delete'),
                      (PadGlyph.y, _symbols ? 'Letters' : 'Symbols'),
                      const (PadGlyph.leftClick, 'Shift (hold: Caps Lock)'),
                      const (PadGlyph.lb, 'Field up'),
                      const (PadGlyph.rb, 'Field down'),
                      (PadGlyph.menu, _field == _fields.last ? _goLabel : 'Next'),
                      (PadGlyph.b, _mode == _Mode.invite ? 'Back' : 'Change server'),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _couchFields() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_title, style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w800)),
        if (_note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(_note, style: const TextStyle(color: NasColors.muted, fontSize: 26, height: 1.35)),
        ],
        const SizedBox(height: 34),
        for (final f in _fields) ...[
          Text(_label(f),
              style: TextStyle(
                  color: f == _field ? NasColors.amber : NasColors.muted,
                  fontSize: 24,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => setState(() => _field = f),
            child: Container(
              height: 84,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: f == _field ? NasColors.amber : Colors.transparent, width: 3),
              ),
              // Long text runs off the left, so its end stays in view.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Text(_shown(f),
                    key: ValueKey('couch-${f.name}'),
                    maxLines: 1,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 38, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
        SizedBox(
          height: 80,
          child: Text(_busy ? 'One moment…' : _error ?? '',
              style: TextStyle(
                  color: _busy ? NasColors.muted : NasColors.bad, fontSize: 26, height: 1.3)),
        ),
      ],
    );
  }

  String _shown(_Field f) {
    final t = _text[f]!.text;
    final s = f == _Field.password && !_show ? '•' * t.characters.length : t;
    return f == _field ? '$s▏' : s;
  }

  Widget _keyboard() {
    final rows = _rows;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (r, keys) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: r == rows.length - 1 ? 26 : 0, bottom: 12),
            child: Row(
              children: [
                for (final (c, k) in keys.indexed)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: GestureDetector(
                        onTap: _busy ? null : () => _press(k),
                        child: _keyCap(k, focused: r == _row && c == _col),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _keyCap(String k, {required bool focused}) {
    final label = switch (k) {
      'SHIFT' => _shift == _Shift.lock ? 'CAPS LOCK' : 'Shift',
      'SIGNS' => _symbols ? 'abc' : r'!#$ Symbols',
      'SPACE' => 'Space',
      'DELETE' => '⌫',
      'SHOW' => _show ? 'Hide' : 'Show',
      'GO' => _goLabel,
      'INVITE' => 'I have an invite code',
      'SIGNIN' => 'I have an account',
      _ => k,
    };
    // Lit while it does something: a gold outline, and solid gold for Caps Lock.
    final lit = (k == 'SHIFT' && _shift != _Shift.off) ||
        (k == 'SIGNS' && _symbols) ||
        (k == 'SHOW' && _show);
    final solid = k == 'GO' || (k == 'SHIFT' && _shift == _Shift.lock);
    final ink = solid || focused
        ? NasColors.bg
        : lit
            ? NasColors.amber
            : Colors.white;
    return AnimatedScale(
      duration: const Duration(milliseconds: 120),
      scale: focused ? 1.08 : 1,
      child: Container(
        height: 82,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: solid && !(focused && k == 'GO')
              ? NasColors.amber
              : focused
                  ? Colors.white
                  : lit
                      ? NasColors.amber.withValues(alpha: 0.16)
                      : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              width: 5,
              color: focused && solid
                  ? Colors.white
                  : lit
                      ? NasColors.amber
                      : Colors.transparent),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (k == 'SHIFT') ...[
                Icon(_shift == _Shift.lock ? Icons.keyboard_capslock : Icons.arrow_upward,
                    color: ink, size: 30),
                const SizedBox(width: 8),
              ],
              Text(label,
                  style: TextStyle(
                      color: ink,
                      fontSize: k == 'SHIFT' && _shift == _Shift.lock
                          ? 22
                          : k.length > 1
                              ? 26
                              : 34,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}
