import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/home.dart';
import '../services/api_service.dart';
import '../services/cast_controller.dart';
import '../services/flag_service.dart';
import '../services/fullscreen.dart';
import '../services/update_notes.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import 'big_picture/big_picture_screen.dart';
import 'cast_picker.dart';
import 'home_widgets.dart';
import 'remote_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.baseUrl});

  final String baseUrl;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final ApiService _api = ApiService(widget.baseUrl);
  late Future<HomeData> _future;
  UpdateInfo? _update;

  @override
  void initState() {
    super.initState();
    FlagService.register(this, 'library', widget.baseUrl);
    _future = _api.getHome();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
  }

  @override
  void dispose() {
    FlagService.unregister(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    // Re-scan the disk (add new files + prune deleted ones), then reload — so
    // Refresh actually reflects the library on disk, not just a DB re-read.
    await _api.triggerScan();
    setState(() => _future = _api.getHome());
    await _future;
  }

  // Connect from the home screen; the movie you open next casts to this device.
  void _openCast(CastController cast) => showModalBottomSheet(
        context: context,
        backgroundColor: NasColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
        builder: (_) => CastPicker(
          cast: cast,
          onPick: (d) {
            Navigator.pop(context);
            cast.connect(d);
          },
          onDisconnect: () {
            cast.disconnect();
            Navigator.pop(context);
          },
        ),
      );

  Future<void> _checkUpdate() async {
    final info = await UpdateService.checkForUpdate(widget.baseUrl);
    // A persistent banner on the library — not a SnackBar, which fires whenever
    // the async check lands (often after you've opened a movie) and shows up on
    // whatever screen is current.
    if (mounted && info != null) setState(() => _update = info);
  }

  Widget _updateBanner() {
    final u = _update!;
    return Material(
      color: NasColors.amber.withValues(alpha: 0.14),
      child: InkWell(
        onTap: () => showDialog(
          context: context,
          builder: (_) => UpdateDialog(baseUrl: widget.baseUrl, info: u),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
          child: Row(
            children: [
              const Icon(Icons.system_update, color: NasColors.amber, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Update available — build ${u.buildNumber}',
                    style: const TextStyle(
                        color: NasColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w500)),
              ),
              const Text('Update',
                  style: TextStyle(
                      color: NasColors.amber, fontWeight: FontWeight.w600)),
              IconButton(
                onPressed: () => setState(() => _update = null),
                icon: const Icon(Icons.close, color: NasColors.muted, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            const Icon(Icons.movie_outlined, color: NasColors.amber, size: 22),
            const SizedBox(width: 8),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: NasColors.text,
                ),
                children: [
                  TextSpan(text: 'NAS'),
                  TextSpan(
                    text: 'Cinema',
                    style: TextStyle(color: NasColors.amber),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => SearchScreen(baseUrl: widget.baseUrl),
            )),
            tooltip: 'Search',
            icon: const Icon(Icons.search, color: NasColors.muted),
          ),
          if (isDesktop)
            IconButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => BigPictureScreen(baseUrl: widget.baseUrl),
                  settings: const RouteSettings(name: 'library'),
                ),
              ),
              tooltip: 'Big Picture',
              icon: const Icon(Icons.tv, color: NasColors.muted),
            ),
          if (isDesktop)
            IconButton(
              onPressed: toggleFullscreen,
              tooltip: 'Fullscreen (F11)',
              icon: const Icon(Icons.fullscreen, color: NasColors.muted),
            ),
          // Connect to the TV from here, then pick a movie. Consumer so only
          // the button repaints on cast updates, not the whole grid.
          Consumer<CastController>(
            builder: (_, cast, _) => cast.supported
                ? IconButton(
                    onPressed: () => _openCast(cast),
                    tooltip: 'Cast to TV',
                    icon: Icon(
                        cast.isConnected ? Icons.cast_connected : Icons.cast,
                        color: cast.isConnected
                            ? NasColors.amber
                            : NasColors.muted),
                  )
                : const SizedBox.shrink(),
          ),
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, color: NasColors.muted),
            tooltip: 'Refresh',
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const SettingsScreen(),
            )),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined, color: NasColors.muted),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_update != null) _updateBanner(),
          Expanded(
            child: FutureBuilder<HomeData>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: NasColors.amber),
                  );
                }
                if (snap.hasError) {
                  return _Message(
                    icon: Icons.error_outline,
                    color: NasColors.bad,
                    text: 'Could not load library:\n${snap.error}',
                  );
                }
                final data = snap.data;
                final empty = data == null ||
                    (data.featured.isEmpty &&
                        data.rails.every((r) => r.movies.isEmpty));
                if (empty) {
                  return const _Message(
                    icon: Icons.local_movies_outlined,
                    color: NasColors.muted,
                    text: 'No movies yet — run a library scan on the server.',
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: NasColors.amber,
                  backgroundColor: NasColors.surface,
                  child: HomeView(data: data, baseUrl: widget.baseUrl),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: _NowCastingBar(baseUrl: widget.baseUrl),
    );
  }
}

/// Persistent bar shown while a cast session is live, so you can browse the
/// library and still see/return to what's playing on the TV.
class _NowCastingBar extends StatelessWidget {
  const _NowCastingBar({required this.baseUrl});

  final String baseUrl;

  @override
  Widget build(BuildContext context) {
    final cast = context.watch<CastController>();
    if (!cast.isConnected) return const SizedBox.shrink();
    return Material(
      color: NasColors.surface,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => RemoteScreen(baseUrl: baseUrl)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            child: Row(
              children: [
                const Icon(Icons.cast_connected,
                    color: NasColors.amber, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cast.castingTitle.isEmpty ? 'Casting' : cast.castingTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: NasColors.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w600),
                      ),
                      Text('on ${cast.connectedDevice?.name ?? 'TV'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: NasColors.muted, fontSize: 11)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => cast.isPlaying ? cast.pause() : cast.play(),
                  icon: Icon(cast.isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white),
                ),
                IconButton(
                  onPressed: () => cast.disconnect(),
                  icon: const Icon(Icons.stop, color: NasColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 40),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: NasColors.muted, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

/// The update box. 2026-12-26 redesign (Matt: "a big ass box of plain text and
/// I'm not sure what to do with it as a new user"): a clear headline, only the
/// What's-new lines this device hasn't seen (UpdateNotes), one plain sentence
/// on what happens, and two obvious buttons. "Update now" has focus, so the
/// controller's A installs and B / Esc closes.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.baseUrl, required this.info});

  final String baseUrl;
  final UpdateInfo info;

  @override
  State<UpdateDialog> createState() => UpdateDialogState();
}

class UpdateDialogState extends State<UpdateDialog> {
  double? _progress;
  bool _busy = false;
  bool _installing = false;
  String? _error;
  late final List<UpdateNote> _all = UpdateNotes.parse(widget.info.changelog);
  List<UpdateNote>? _show; // null until the seen-list has loaded (no flicker)
  int _more = 0;

  @override
  void initState() {
    super.initState();
    UpdateNotes.loadSeen().then((seen) {
      if (!mounted) return;
      final p = UpdateNotes.pick(_all, seen);
      setState(() {
        _show = p.show;
        _more = p.more;
      });
    }, onError: (_) {
      if (!mounted) return;
      final p = UpdateNotes.pick(_all, null);
      setState(() {
        _show = p.show;
        _more = p.more;
      });
    });
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _installing = false;
      _progress = 0;
      _error = null;
    });
    try {
      final path = await UpdateService.downloadUpdate(
        widget.baseUrl,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) setState(() => _installing = true);
      // These notes are now on this device: the next update box won't
      // repeat them.
      try {
        await UpdateNotes.markSeen(_all);
      } catch (_) {}
      await UpdateService.applyUpdate(path);
      // Android: the system installer takes over (we stay). Windows: exits.
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _busy = false;
          _installing = false;
        });
      }
    }
  }

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String get _subtitle {
    final mb = widget.info.sizeBytes / 1024 / 1024;
    return [
      'NASCinema ${widget.info.version}',
      'build ${widget.info.buildNumber}',
      if (mb > 0) '${mb.toStringAsFixed(0)} MB',
    ].join('  \u00b7  ');
  }

  @override
  Widget build(BuildContext context) {
    final show = _show;
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        backgroundColor: NasColors.surface,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700, maxHeight: 760),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(34, 30, 34, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                const SizedBox(height: 24),
                const Text("WHAT'S NEW",
                    style: TextStyle(
                        color: NasColors.amber,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6)),
                const SizedBox(height: 12),
                if (show == null)
                  const SizedBox(height: 40)
                else if (show.isEmpty)
                  const Text('Small fixes and improvements.',
                      style: TextStyle(color: NasColors.text, fontSize: 18))
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final n in show) _note(n),
                          if (_more > 0)
                            Padding(
                              padding: const EdgeInsets.only(left: 28, top: 2),
                              child: Text(
                                  '+ $_more more improvement${_more == 1 ? '' : 's'}',
                                  style: const TextStyle(
                                      color: NasColors.muted, fontSize: 15)),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                _whatHappens(),
                const SizedBox(height: 22),
                if (_busy) _progressArea() else _buttons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
                color: NasColors.amber.withValues(alpha: 0.16),
                shape: BoxShape.circle),
            child: const Icon(Icons.system_update_alt_rounded,
                color: NasColors.amber, size: 32),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('A new update is ready',
                    style: TextStyle(
                        color: NasColors.text,
                        fontSize: 27,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(_subtitle,
                    style:
                        const TextStyle(color: NasColors.muted, fontSize: 15)),
              ],
            ),
          ),
        ],
      );

  Widget _note(UpdateNote n) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.auto_awesome_rounded,
                  color: NasColors.amber, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (n.title.isNotEmpty)
                    Text(n.title,
                        style: const TextStyle(
                            color: NasColors.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w600)),
                  if (n.summary.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(n.summary,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: NasColors.muted,
                              fontSize: 15.5,
                              height: 1.35)),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _whatHappens() => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
            color: NasColors.surfaceRaised,
            borderRadius: BorderRadius.circular(12)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded,
                color: NasColors.muted, size: 21),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  _android
                      ? 'Android will ask you to confirm the install. Your watch progress is saved.'
                      : 'NASCinema closes, updates and reopens by itself \u2014 about a minute. Your watch progress is saved.',
                  style: const TextStyle(
                      color: NasColors.muted, fontSize: 15.5, height: 1.35)),
            ),
          ],
        ),
      );

  static final _focusRing = WidgetStateProperty.resolveWith<BorderSide?>(
      (s) => s.contains(WidgetState.focused)
          ? const BorderSide(color: Colors.white, width: 3)
          : null);

  Widget _buttons() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                  "The update didn't download. Check that the NAS is on, then try again.\n($_error)",
                  style: const TextStyle(color: NasColors.bad, fontSize: 13)),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: NasColors.text,
                  side: BorderSide(
                      color: NasColors.muted.withValues(alpha: 0.5)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
                  shape: const StadiumBorder(),
                ).copyWith(side: WidgetStateProperty.resolveWith((s) =>
                    s.contains(WidgetState.focused)
                        ? const BorderSide(color: Colors.white, width: 3)
                        : BorderSide(
                            color: NasColors.muted.withValues(alpha: 0.5)))),
                child: const Text('Not now', style: TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                autofocus: true, // big picture: A installs straight away
                onPressed: _start,
                style: FilledButton.styleFrom(
                  backgroundColor: NasColors.amber,
                  foregroundColor: Colors.black,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 30, vertical: 18),
                  shape: const StadiumBorder(),
                ).copyWith(side: _focusRing),
                icon: const Icon(Icons.download_rounded, size: 23),
                label: Text(_error != null ? 'Try again' : 'Update now',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      );

  Widget _progressArea() {
    final pct = ((_progress ?? 0) * 100).clamp(0, 100).toStringAsFixed(0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
              value: _installing ? null : _progress,
              minHeight: 8,
              color: NasColors.amber,
              backgroundColor: NasColors.surfaceRaised),
        ),
        const SizedBox(height: 10),
        Text(
            _installing
                ? 'Installing \u2014 NASCinema will reopen in a moment\u2026'
                : 'Downloading\u2026 $pct%',
            style: const TextStyle(color: NasColors.muted, fontSize: 13)),
      ],
    );
  }
}
