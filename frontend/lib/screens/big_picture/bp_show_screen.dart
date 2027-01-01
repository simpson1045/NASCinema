import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/movie_file.dart';
import '../../models/show.dart';
import '../../services/api_service.dart';
import '../../services/flag_service.dart';
import '../../services/gamepad/pad_dispatch.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pad_hints.dart';
import '../player/player_view.dart'
    show playerLastServerSubtitle, playerLastSubtitle, playerResetLastSubtitle;
import '../player_screen.dart';
import 'bp_hero.dart' show bpLogoOver;
import 'bp_read_more.dart';
import 'bp_track_picker.dart';

/// A TV show page: backdrop, logo over "2022 · 2 seasons · TV-14", the
/// description, Play/Resume (the next episode), season tabs and the
/// season's episodes. LB/RB switch seasons from anywhere. When an episode
/// ends, the next one starts by itself.
class BpShowScreen extends StatefulWidget {
  const BpShowScreen({
    super.key,
    required this.baseUrl,
    required this.show,
    this.playEpisodeId,
    this.playFromStart = false,
  });

  final String baseUrl;
  // What the home row already knows; the full page is fetched.
  final Show show;
  // From Up Next on the home screen: open straight into this episode.
  final int? playEpisodeId;
  // With playEpisodeId (remote control): ignore its resume point.
  final bool playFromStart;

  @override
  State<BpShowScreen> createState() => _BpShowScreenState();
}

enum _Row { overview, buttons, seasons, episodes }

class _BpShowScreenState extends State<BpShowScreen> {
  final _focus = FocusNode(debugLabel: 'bp-show');
  late final _api = ApiService(widget.baseUrl);
  ShowDetail? _d;
  bool _loading = true;

  _Row _row = _Row.buttons;
  int _button = 0; // 0 = Play/Resume, 1 = Start Over (when resuming)
  int _seasonIdx = 0;
  int _episodeIdx = 0;

  // One key per season tab, so the selected tab can be scrolled into view
  // (a 21-season show runs off the right edge — Whose Line).
  final _tabKeys = <int, GlobalKey>{};

  void _revealSeason() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _tabKeys[_seasonIdx]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            alignment: 0.35, duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic);
      }
    });
  }

  static const _cardW = 420.0;
  static const _cardH = 236.0;
  static const _gap = 28.0;
  // Card text: title / S·E · aired · runtime / quality — one line each, fixed
  // line heights, so the focused episode's description can sit right under
  // them (it was pinned at y 975 and the wrapped "Stereo" line pushed every
  // title into it, 2026-10-26).
  static const _railTop = 650.0;
  static const _cardTextH = 10 + 26 * 1.2 + 20 * 1.2 + 18 * 1.2; // gap + 3 lines

  Show get _show => _d?.show ?? widget.show;
  List<ShowSeason> get _seasons => _d?.seasons ?? const [];
  int? get _seasonNo => _seasons.isEmpty ? null : _seasons[_seasonIdx].number;
  List<Episode> get _eps => (_d?.episodes ?? const [])
      .where((e) => e.season == _seasonNo)
      .toList();
  Episode? get _nextUp => _d?.nextUp;
  bool get _resuming => (_nextUp?.progress ?? 0) > 0;

  List<_Row> get _rows => [
        if ((_show.overview ?? '').isNotEmpty) _Row.overview,
        _Row.buttons,
        if (_seasons.length > 1) _Row.seasons,
        if (_eps.isNotEmpty) _Row.episodes,
      ];

  @override
  void initState() {
    super.initState();
    PadDispatch.add(_onPad);
    FlagService.register(this, 'bp-show', widget.baseUrl, () {
      final e = _eps.isEmpty ? null : _eps[_episodeIdx.clamp(0, _eps.length - 1)];
      return {'show_id': _show.id, 'show_title': _show.title,
              'episode_id': e?.id, 'episode': e?.code};
    });
    _load(first: true);
  }

  @override
  void dispose() {
    PadDispatch.remove(_onPad);
    FlagService.unregister(this);
    _focus.dispose();
    super.dispose();
  }

  /// Fetch (or re-fetch after playback). The first load lands on the
  /// next-up episode's season with it highlighted.
  Future<void> _load({bool first = false}) async {
    try {
      final d = await _api.getShow(widget.show.id);
      if (!mounted) return;
      setState(() {
        _d = d;
        _loading = false;
        if (first) _focusEpisode(d.nextUp ?? (d.episodes.isEmpty ? null : d.episodes.first));
      });
      _revealSeason();
      if (first && widget.playEpisodeId != null) {
        final e = d.episodes.where((e) => e.id == widget.playEpisodeId).firstOrNull;
        if (e != null) unawaited(_play(e, fromStart: widget.playFromStart));
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _focusEpisode(Episode? e) {
    if (e == null) return;
    final s = _seasons.indexWhere((s) => s.number == e.season);
    if (s >= 0) _seasonIdx = s;
    final i = _eps.indexWhere((x) => x.id == e.id);
    _episodeIdx = i < 0 ? 0 : i;
  }

  // ── Playback ───────────────────────────────────────────────────────────────

  /// "22 min · Aired Aug 5, 1998" for the Up Next screen.
  static String _upNextMeta(Episode e) {
    final mins = _minutes(e);
    final aired = _airDate(e);
    return [
      if (mins > 0) '$mins min',
      if (aired != null) 'Aired $aired',
    ].join('  ·  ');
  }

  static int _minutes(Episode e) =>
      e.runtime ?? (e.files.isNotEmpty ? ((e.files.first.duration ?? 0) / 60).round() : 0);

  /// "Aug 5, 1998", or null when TMDB has no date.
  static String? _airDate(Episode e) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final d = DateTime.tryParse(e.airDate ?? '');
    return d == null ? null : '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  // What was on in the player that's open (or the last one): this show, and
  // the ones that came on after it.
  final _been = <int, ShowDetail>{};

  /// Play one episode; when it ends, the next one starts by itself.
  Future<void> _play(Episode e, {bool fromStart = false}) async {
    var ep = e;
    var restart = fromStart;
    while (mounted) {
      if (ep.files.isEmpty) return;
      final pick = await TrackPick.loadEpisode(ep.id, ep.files);
      final f = ep.files.where((x) => x.id == pick?.fileId).firstOrNull ?? ep.files.first;
      final sub = await _defaultSub(f);
      if (!mounted) return;
      playerResetLastSubtitle();
      var current = ep; // advances as the player moves on in place
      // After the last episode a similar show comes on, in the same player.
      var on = _d ?? ShowDetail(show: _show, episodes: [ep]);
      _been
        ..clear()
        ..[on.show.id] = on;
      final result = await Navigator.of(context).push<Object?>(MaterialPageRoute(
        builder: (_) => PlayerScreen(
          fileId: f.id,
          baseUrl: widget.baseUrl,
          title: '${_show.title} · ${ep.code} · ${ep.displayTitle}',
          startAt: restart ? 0 : null,
          audioTrack: pick?.audio ?? TrackPick.defaultAudio(f),
          subtitleTrack: pick != null ? pick.subtitle : sub,
          externalSubtitle: pick == null ? null : (pick.external ?? ''),
          versions: ep.files,
          popOnEnd: true,
          backdropUrl: ep.stillUrl(size: 'original') ?? _show.backdropUrl(size: 'original'),
          onSubtitleDownloaded: _rememberDownload,
          onBackTo: (id) {
            for (final d in _been.values) {
              for (final e in d.episodes) {
                if (e.files.any((f) => f.id == id)) {
                  on = d;
                  current = e;
                  return;
                }
              }
            }
          },
          upNext: () async {
            var d = on;
            var reason = '';
            var n = _after(current, d);
            if (n == null) {
              final like = await _api.getShowUpNext(d.show.id, skip: _been.keys);
              if (like == null) return null;
              d = await _api.getShow(like.show.id);
              reason = like.reason;
              n = d.nextUp;
            }
            if (n == null || n.files.isEmpty) return null;
            final next = n;
            final np = await TrackPick.loadEpisode(n.id, n.files);
            final nf = n.files.where((x) => x.id == np?.fileId).firstOrNull ?? n.files.first;
            // Embedded subtitles carry over by themselves. Say which one only
            // when this episode has its own pick - or the one ending has a
            // downloaded subtitle, which can't carry over.
            final own = np != null ||
                (await TrackPick.loadEpisode(current.id, current.files))?.external != null;
            return UpNextInfo(
              fileId: nf.id,
              subtitleTrack: !own ? null : np != null ? np.subtitle : await _defaultSub(nf),
              externalSubtitle: np == null ? null : (np.external ?? ''),
              title: '${d.show.title} · ${n.code} · ${n.displayTitle}',
              heading: d.show.title,
              reason: reason,
              subtitle: n.season == 0
                  ? 'Special'
                  : 'Season ${n.season} · Episode ${n.numberEnd != null ? '${n.number}–${n.numberEnd}' : n.number ?? ''}',
              name: n.displayTitle,
              meta: _upNextMeta(n),
              overview: n.overview,
              backdropUrl: n.stillUrl(size: 'original') ?? d.show.backdropUrl(size: 'original'),
              logoUrl: d.logo,
              versions: n.files,
              onStart: () {
                current = next;
                on = d;
                _been[d.show.id] = d;
              },
            );
          },
        ),
      ));
      ep = current;
      if (result != 'ended') await _keepSubtitleChoice(ep);
      if (!mounted) return;
      _focus.requestFocus();
      await _load();
      // It ended in another show: this page stays where this one is.
      final here = on.show.id == _show.id;
      final next = result == 'ended' && here ? _after(ep) : null;
      if (next == null) {
        setState(() => _focusEpisode(_d?.nextUp ?? (here ? ep : e)));
        _revealSeason();
        return;
      }
      FlagService.say('Up next: ${next.code} · ${next.displayTitle}');
      setState(() => _focusEpisode(next));
      ep = next;
      restart = true;
    }
  }

  static Future<int?> _defaultSub(MovieFile f) async =>
      (await TrackPick.subtitlesHabit() ? TrackPick.preferredSubtitle(f) : null) ??
      (TrackPick.autoSubtitle(f) == null ? 0 : null);

  /// Found while watching (Y, Search online): that episode's pick from now on.
  Future<void> _rememberDownload(int fileId, String subtitle) async {
    final e = _been.values
        .expand((d) => d.episodes)
        .where((e) => e.files.any((f) => f.id == fileId))
        .firstOrNull;
    if (e == null) return;
    final pick = await TrackPick.loadEpisode(e.id, e.files) ??
        await TrackPick.defaults(e.files);
    await pick
        ?.copyWith(fileId: fileId, external: subtitle, subtitle: 0)
        .saveEpisode(e.id);
  }

  /// An episode with a downloaded subtitle: if another one was chosen in the
  /// player's own menu (or subtitles were turned off), remember that instead.
  static Future<void> _keepSubtitleChoice(Episode e) async {
    final pick = await TrackPick.loadEpisode(e.id, e.files);
    final sid = playerLastSubtitle();
    if (pick?.external == null || sid == null) return;
    final server = playerLastServerSubtitle();
    final f = e.files.where((f) => f.id == pick!.fileId).firstOrNull;
    final TrackPick next;
    if (server != null) {
      next = pick!.copyWith(external: server, subtitle: 0);
    } else if (sid == 0 || (f?.subtitleTracks.any((t) => t.id == sid) ?? false)) {
      next = pick!.copyWith(subtitle: sid, clearExternal: true);
    } else {
      return;
    }
    if (!next.same(pick)) await next.saveEpisode(e.id);
  }

  /// X on an episode: its audio and subtitles, with the online search.
  bool _openTracks() {
    final e = _focusedEp;
    if (e == null || e.files.isEmpty) return false;
    unawaited(_pickTracks(e));
    return true;
  }

  Future<void> _pickTracks(Episode e) async {
    var now = await TrackPick.loadEpisode(e.id, e.files);
    if (now == null) {
      now = await TrackPick.defaults(e.files);
      // A subtitle matched to this file turns itself on - show it as chosen.
      try {
        final subs = (await _api.getSubtitles(now!.fileId)).subtitles;
        if (subs.any((s) => s['id'] == 'en-matched')) {
          now = now.copyWith(subtitle: 0, external: 'en-matched');
        }
      } catch (_) {}
    }
    if (!mounted || now == null) return;
    final result = await Navigator.of(context).push<TrackPick>(MaterialPageRoute(
      builder: (_) => BpTrackPicker(
        title: '${_show.title} · ${e.code} · ${e.displayTitle}',
        files: e.files,
        initial: now!,
        baseUrl: widget.baseUrl,
      ),
    ));
    if (!mounted) return;
    _focus.requestFocus();
    // Just looking (nothing changed) isn't a choice.
    if (result != null && !result.same(now)) await result.saveEpisode(e.id);
  }

  /// The episode after [e] in watch order (specials last), if any.
  Episode? _after(Episode e, [ShowDetail? d]) {
    final all = (d ?? _d)?.episodes ?? const <Episode>[];
    final i = all.indexWhere((x) => x.id == e.id);
    if (i < 0 || i + 1 >= all.length) return null;
    final next = all[i + 1];
    // Don't roll from the last real episode into the Specials.
    return (next.season == 0 && e.season != 0) ? null : next;
  }

  void _activate() {
    switch (_row) {
      case _Row.overview:
        showBpReadMore(context, title: _show.title, subtitle: _meta(), text: _show.overview ?? '');
      case _Row.buttons:
        final e = _nextUp ?? (_d?.episodes.firstOrNull);
        if (e != null) _play(e, fromStart: _button == 1 || _nextUp == null);
      case _Row.seasons:
        setState(() => _row = _Row.episodes);
      case _Row.episodes:
        if (_eps.isNotEmpty) _play(_eps[_episodeIdx.clamp(0, _eps.length - 1)]);
    }
  }

  // ── Navigation ─────────────────────────────────────────────────────────────

  void _moveRow(int dir) {
    final rows = _rows;
    final i = rows.indexOf(_row);
    final j = (i + dir).clamp(0, rows.length - 1);
    if (j != i) setState(() => _row = rows[j]);
  }

  void _season(int dir) {
    final n = _seasons.length;
    if (n < 2) return;
    final s = (_seasonIdx + dir).clamp(0, n - 1);
    if (s == _seasonIdx) return;
    setState(() {
      _seasonIdx = s;
      _episodeIdx = 0;
    });
    _revealSeason();
  }

  void _sideways(int dir) {
    switch (_row) {
      case _Row.buttons:
        final n = _resuming ? 2 : 1;
        setState(() => _button = (_button + dir).clamp(0, n - 1));
      case _Row.seasons:
        _season(dir);
      case _Row.episodes:
        final n = _eps.length;
        setState(() => _episodeIdx = (_episodeIdx + dir).clamp(0, n - 1));
      case _Row.overview:
        break;
    }
  }

  bool _onPad(PadButton b) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    switch (b) {
      case PadButton.b:
        Navigator.of(context).maybePop();
      case PadButton.up:
        _moveRow(-1);
      case PadButton.down:
        _moveRow(1);
      case PadButton.left:
        _sideways(-1);
      case PadButton.right:
        _sideways(1);
      case PadButton.lb:
        _season(-1);
      case PadButton.rb:
        _season(1);
      case PadButton.a:
        _activate();
      case PadButton.y:
        if (!_episodeDetails()) return false;
      case PadButton.x:
        if (!_openTracks()) return false;
      default:
        return false;
    }
    return true;
  }

  Episode? get _focusedEp {
    final eps = _eps;
    if (_row != _Row.episodes || eps.isEmpty) return null;
    return eps[_episodeIdx.clamp(0, eps.length - 1)];
  }

  /// The focused episode with something to read, or null.
  Episode? get _detailsEp {
    final e = _focusedEp;
    return (e?.overview ?? '').isNotEmpty ? e : null;
  }

  /// Y: the focused episode's whole description — the line under the cards
  /// cuts it off with "…" (Matt, 2026-10-26).
  bool _episodeDetails() {
    final e = _detailsEp;
    if (e == null) return false;
    final mins = _minutes(e);
    showBpReadMore(context,
        title: e.displayTitle,
        subtitle: [e.code, ?_airDate(e), if (mins > 0) '$mins min'].join(' · '),
        text: e.overview!);
    return true;
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final b = {
      LogicalKeyboardKey.arrowLeft: PadButton.left,
      LogicalKeyboardKey.arrowRight: PadButton.right,
      LogicalKeyboardKey.arrowUp: PadButton.up,
      LogicalKeyboardKey.arrowDown: PadButton.down,
      LogicalKeyboardKey.enter: PadButton.a,
      LogicalKeyboardKey.escape: PadButton.b,
      LogicalKeyboardKey.backspace: PadButton.b,
      LogicalKeyboardKey.pageUp: PadButton.lb,
      LogicalKeyboardKey.pageDown: PadButton.rb,
      LogicalKeyboardKey.keyX: PadButton.x,
    }[e.logicalKey];
    if (b == null) return KeyEventResult.ignored;
    _onPad(b);
    return KeyEventResult.handled;
  }

  // ── Layout ─────────────────────────────────────────────────────────────────

  String _meta() {
    final s = _show;
    final seasons = _seasons.where((x) => x.number != 0).length;
    return [
      if (s.year != null) '${s.year}',
      if (seasons > 0) '$seasons season${seasons == 1 ? '' : 's'}',
      if ((s.certification ?? '').isNotEmpty) s.certification!,
      if (s.genres.isNotEmpty) s.genres.take(2).join(', '),
    ].join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NasColors.bg,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(width: 1920, height: 1080, child: ClipRect(child: _canvas())),
          ),
        ),
      ),
    );
  }

  Widget _canvas() {
    final backdrop = _show.backdropUrl(size: 'original');
    final eps = _eps;
    final focusedEp = eps.isEmpty ? null : eps[_episodeIdx.clamp(0, eps.length - 1)];
    return Stack(
      fit: StackFit.expand,
      children: [
        if (backdrop != null)
          Image.network(backdrop,
              fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x550A0E27), Color(0xCC0A0E27), Color(0xFF0A0E27)],
              stops: [0.0, 0.42, 0.66],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xCC0A0E27), Color(0x000A0E27)],
              stops: [0.0, 0.6],
            ),
          ),
        ),
        Positioned(left: 90, top: 70, width: 1100, child: _header()),
        Positioned(left: 90, top: 470, child: _buttons()),
        if (_seasons.length > 1) Positioned(left: 90, right: 0, top: 570, height: 60, child: _seasonTabs()),
        Positioned(
          left: 0,
          right: 0,
          top: _railTop,
          height: _cardH + _cardTextH + 8,
          child: _loading && eps.isEmpty
              ? const Center(child: CircularProgressIndicator(color: NasColors.amber))
              : _episodeRail(eps),
        ),
        if (focusedEp != null && _row == _Row.episodes)
          Positioned(
            left: 90,
            top: _railTop + _cardH + _cardTextH + 12,
            width: 1000, // clear of the pad hints, bottom right
            child: Text(
              focusedEp.overview ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFDDE2F5), fontSize: 22, height: 1.2),
            ),
          ),
        Positioned(
          right: 90,
          bottom: 30,
          child: PadHints([
            if (_seasons.length > 1) (PadGlyph.lb, 'Season'),
            if (_seasons.length > 1) (PadGlyph.rb, ''),
            (PadGlyph.a, _row == _Row.overview ? 'Read more' : 'Play'),
            if (_focusedEp?.files.isNotEmpty ?? false) (PadGlyph.x, 'Audio & Subtitles'),
            if (_detailsEp != null) (PadGlyph.y, 'Details'),
            (PadGlyph.b, 'Back'),
          ], size: 30, fontSize: 20),
        ),
      ],
    );
  }

  Widget _header() {
    final logoUrl = _d?.logo;
    final titleText = Align(
      alignment: Alignment.bottomCenter,
      child: Text(_show.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: const TextStyle(color: Colors.white, fontSize: 72, fontWeight: FontWeight.w800)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Logo centred over its line (house rule).
        bpLogoOver(
          logo: logoUrl == null
              ? titleText
              : Image.network(logoUrl,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  errorBuilder: (_, _, _) => titleText),
          below: Text(_meta(),
              style: const TextStyle(color: NasColors.text, fontSize: 30, fontWeight: FontWeight.w700)),
          logoHeight: 170,
          gap: 22,
          maxWidth: 760,
        ),
        if ((_show.overview ?? '').isNotEmpty) ...[
          const SizedBox(height: 22),
          bpOverviewFocus(
            width: 1000,
            focused: _row == _Row.overview,
            child: SizedBox(
              width: 1000,
              child: Text(_show.overview!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFDDE2F5), fontSize: 28, height: 1.35)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buttons() {
    final e = _nextUp;
    final label = e == null
        ? 'Play from the start'
        : (_resuming ? 'Resume ${e.code}' : 'Play ${e.code}');
    return Row(children: [
      _btn(Icons.play_arrow_rounded, label, 0, primary: true, progress: e?.progress),
      if (_resuming) ...[
        const SizedBox(width: 24),
        _btn(Icons.replay_rounded, 'Start Over', 1),
      ],
    ]);
  }

  Widget _btn(IconData icon, String label, int i, {bool primary = false, double? progress}) {
    final focused = _row == _Row.buttons && _button == i;
    return GestureDetector(
      onTap: () {
        setState(() {
          _row = _Row.buttons;
          _button = i;
        });
        _activate();
      },
      child: AnimatedScale(
        duration: const Duration(milliseconds: 140),
        scale: focused ? 1.06 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 18),
          decoration: BoxDecoration(
            color: focused
                ? (primary ? NasColors.amber : Colors.white)
                : const Color(0x332A3070),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: focused ? Colors.white : const Color(0x55FFFFFF), width: 2),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 38, color: focused ? Colors.black : Colors.white),
              const SizedBox(width: 12),
              Text(label,
                  style: TextStyle(
                      color: focused ? Colors.black : Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w700)),
            ]),
            if (progress != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: 220,
                height: 5,
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: const Color(0x44000000),
                  color: focused ? Colors.black : NasColors.amber,
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _seasonTabs() {
    final focusedRow = _row == _Row.seasons;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Every tab built (a show has a couple dozen seasons at most), so the
      // selected one can always be scrolled into view.
      child: Row(children: [
        for (var i = 0; i < _seasons.length; i++) ...[
          if (i > 0) const SizedBox(width: 14),
          _seasonTab(i, focusedRow),
        ],
        const SizedBox(width: 90),
      ]),
    );
  }

  Widget _seasonTab(int i, bool focusedRow) {
    final s = _seasons[i];
    final selected = i == _seasonIdx;
    final focused = focusedRow && selected;
    return GestureDetector(
      key: _tabKeys.putIfAbsent(i, GlobalKey.new),
      onTap: () {
        setState(() {
          _seasonIdx = i;
          _episodeIdx = 0;
        });
        _revealSeason();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
        decoration: BoxDecoration(
          color: focused ? Colors.white : (selected ? const Color(0x55FFFFFF) : Colors.transparent),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: selected ? Colors.white : const Color(0x44FFFFFF), width: 2),
        ),
        child: Text(s.name,
            style: TextStyle(
                color: focused ? Colors.black : Colors.white,
                fontSize: 24,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
      ),
    );
  }

  Widget _episodeRail(List<Episode> eps) {
    final idx = _episodeIdx.clamp(0, eps.isEmpty ? 0 : eps.length - 1);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          left: 90 - idx * (_cardW + _gap),
          top: 0,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < eps.length; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                _episodeCard(eps[i], i),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _episodeCard(Episode e, int i) {
    final focused = _row == _Row.episodes && i == _episodeIdx;
    final url = e.stillUrl();
    final p = e.progress;
    final MovieFile? f = e.files.isEmpty ? null : e.files.first;
    return GestureDetector(
      onTap: () {
        setState(() {
          _row = _Row.episodes;
          _episodeIdx = i;
        });
        _play(e);
      },
      child: SizedBox(
        width: _cardW,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedScale(
              duration: const Duration(milliseconds: 150),
              scale: focused ? 1.06 : 1,
              child: Container(
                width: _cardW,
                height: _cardH,
                decoration: BoxDecoration(
                  color: NasColors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 4),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(fit: StackFit.expand, children: [
                  if (url != null)
                    Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())
                  else
                    Center(
                      child: Text(e.code,
                          style: const TextStyle(color: NasColors.muted, fontSize: 30, fontWeight: FontWeight.w700)),
                    ),
                  if (e.watched)
                    const Positioned(
                      right: 10,
                      top: 10,
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: Color(0xCC000000),
                        child: Icon(Icons.check_rounded, color: NasColors.amber, size: 26),
                      ),
                    ),
                  if (p != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 8,
                      child: ColoredBox(
                        color: const Color(0xB0000000),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: p,
                          child: const ColoredBox(color: NasColors.amber),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Text(e.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: focused ? Colors.white : NasColors.text,
                    fontSize: 26,
                    height: 1.2,
                    fontWeight: FontWeight.w600)),
            Text(
              [e.code, ?_airDate(e), if (_minutes(e) > 0) '${_minutes(e)} min'].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: focused ? NasColors.amber : NasColors.muted,
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w700),
            ),
            if (f?.quality != null)
              Text(f!.quality!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: NasColors.muted, fontSize: 18, height: 1.2, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
