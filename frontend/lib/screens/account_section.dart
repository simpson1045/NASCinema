import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/accounts_api.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Settings: who's signed in, their password, and for admins the people on
/// this server and their invite codes. Nothing on a server without accounts.
class AccountSection extends StatefulWidget {
  const AccountSection({super.key});

  @override
  State<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<AccountSection> {
  List<Person> _people = const [];
  List<Invite> _invites = const [];
  String? _error;

  AccountsApi get _api => AccountsApi(Auth.instance.baseUrl);

  @override
  void initState() {
    super.initState();
    Auth.instance.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    Auth.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (!Auth.instance.isAdmin) return;
    try {
      final people = await _api.people(), invites = await _api.invites();
      if (mounted) {
        setState(() {
          _people = people;
          _invites = invites;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _words(e));
    }
  }

  static String _words(Object e) => e is String ? e : "Couldn't reach the server.";

  /// Do something on the server, say how it went, and show the result.
  Future<void> _run(Future<void> Function() what, [String? done]) async {
    final messenger = ScaffoldMessenger.of(context);
    String? say = done;
    try {
      await what();
    } catch (e) {
      say = _words(e);
    }
    if (say != null) messenger.showSnackBar(SnackBar(content: Text(say)));
    await _load();
  }

  // --- dialogs ----------------------------------------------------------------

  Future<bool> _sure(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  Future<void> _changePassword() async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(
        title: 'Change password',
        note: 'Every other device you\'re signed in on will be signed out.',
        askCurrent: true,
        save: Auth.instance.changePassword,
      ),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed')));
    }
  }

  Future<void> _resetPassword(Person p) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(
        title: 'New password for ${p.username}',
        note: 'They\'ll be signed out everywhere.',
        askCurrent: false,
        save: (_, next) async {
          try {
            await _api.setPassword(p.id, next);
            return null;
          } catch (e) {
            return _words(e);
          }
        },
      ),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed')));
    }
  }

  Future<void> _personAction(Person p, String what) async {
    switch (what) {
      case 'password':
        await _resetPassword(p);
      case 'role':
        await _run(() => _api.setAdmin(p.id, !p.admin));
      case 'revoke':
        await _run(() => _api.signOutEverywhere(p.id), '${p.username} is signed out everywhere');
      case 'remove':
        if (await _sure('Remove ${p.username}?', 'They won\'t be able to sign in anymore.', 'Remove')) {
          await _run(() => _api.remove(p.id));
        }
    }
  }

  // --- drawing ------------------------------------------------------------------

  static const _head = TextStyle(
      color: NasColors.amber, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.1);
  static const _small = TextStyle(color: NasColors.muted, fontSize: 12.5);

  Widget _card(String title, List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(title, style: _head), const SizedBox(height: 8), ...children],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final auth = Auth.instance;
    if (!auth.signedIn) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card('ACCOUNT', [
          Text('Signed in as ${auth.username}${auth.isAdmin ? ' (admin)' : ''}',
              style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 8, children: [
            ElevatedButton(onPressed: _changePassword, child: const Text('Change password')),
            OutlinedButton(
              onPressed: () async {
                if (await _sure('Sign out?', 'You\'ll need your password to get back in.', 'Sign out')) {
                  await Auth.instance.signOut();
                }
              },
              child: const Text('Sign out'),
            ),
          ]),
        ]),
        if (auth.isAdmin)
          _card('PEOPLE', [
            if (_error != null) Text(_error!, style: const TextStyle(color: NasColors.bad)),
            for (final p in _people)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.username, style: const TextStyle(fontSize: 15)),
                subtitle: Text(p.admin ? 'Admin' : 'Can watch', style: _small),
                trailing: p.id == auth.userId
                    ? const Text('You', style: _small)
                    : PopupMenuButton<String>(
                        tooltip: 'Options for ${p.username}',
                        onSelected: (w) => _personAction(p, w),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'role',
                              child: Text(p.admin ? 'Make a regular user' : 'Make an admin')),
                          const PopupMenuItem(value: 'password', child: Text('Set a new password')),
                          const PopupMenuItem(value: 'revoke', child: Text('Sign out everywhere')),
                          const PopupMenuItem(value: 'remove', child: Text('Remove')),
                        ],
                      ),
              ),
            for (final i in _invites)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.mail_outline, color: NasColors.amber),
                title: SelectableText(i.code,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 2)),
                subtitle: Text(_until(i), style: _small),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Copy code',
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: () => Clipboard.setData(ClipboardData(text: i.code)),
                  ),
                  IconButton(
                    tooltip: 'Cancel code',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => _run(() => _api.dropInvite(i.code)),
                  ),
                ]),
              ),
            const SizedBox(height: 4),
            ElevatedButton(
                onPressed: () => _run(_api.invite), child: const Text('Invite someone')),
            const SizedBox(height: 6),
            const Text(
                'Makes a code that works once, for 24 hours. They pick "I have an invite '
                'code" on the sign-in screen and choose their own username and password.',
                style: _small),
          ]),
      ],
    );
  }

  static String _until(Invite i) {
    final e = i.expires;
    if (e == null) return 'Works once';
    final h = e.hour % 12 == 0 ? 12 : e.hour % 12;
    return 'Works once, until ${e.month}/${e.day} at $h:${'${e.minute}'.padLeft(2, '0')} '
        '${e.hour < 12 ? 'AM' : 'PM'}';
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog(
      {required this.title, required this.note, required this.askCurrent, required this.save});

  final String title, note;
  final bool askCurrent;

  /// (current, new) -> null when saved, or what went wrong.
  final Future<String?> Function(String, String) save;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_next.text != _again.text) {
      setState(() => _error = 'The two new passwords aren\'t the same');
      return;
    }
    setState(() => _busy = true);
    final e = await widget.save(_current.text, _next.text);
    if (!mounted) return;
    if (e == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Widget _box(TextEditingController c, String label, {bool last = false}) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: c,
          obscureText: true,
          autofocus: c == (widget.askCurrent ? _current : _next),
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onSubmitted: last ? (_) => _save() : null,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.note, style: const TextStyle(color: NasColors.muted, fontSize: 13.5)),
              if (widget.askCurrent) _box(_current, 'Current password'),
              _box(_next, 'New password (8 or more characters)'),
              _box(_again, 'New password again', last: true),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: const TextStyle(color: NasColors.bad)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
        ],
      );
}
