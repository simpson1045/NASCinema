/// What the player's own screen says about the title that's playing
/// (`/api/player-info/{file}`): who's in it, and facts about it.
library;

class PlayerPerson {
  const PlayerPerson({required this.id, required this.name, this.character, this.photo});

  factory PlayerPerson.fromJson(Map<String, dynamic> j) => PlayerPerson(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: (j['name'] ?? '').toString(),
        character: j['character'] as String?,
        photo: j['photo'] as String?,
      );

  final int id;
  final String name;
  final String? character;
  final String? photo;
}

class PlayerFact {
  const PlayerFact(this.label, this.text);

  factory PlayerFact.fromJson(Map<String, dynamic> j) =>
      PlayerFact((j['label'] ?? '').toString(), (j['text'] ?? '').toString());

  final String label; // "THIS EPISODE"
  final String text;
}

class PlayerInfo {
  const PlayerInfo({
    required this.title,
    this.isMovie = false,
    this.show,
    this.line = '',
    this.logo,
    this.logoSubtitle,
    this.overview,
    this.details = const [],
    this.cast = const [],
    this.facts = const [],
    this.onScreen = const {},
  });

  factory PlayerInfo.fromJson(Map<String, dynamic> j) => PlayerInfo(
        title: (j['title'] ?? '').toString(),
        isMovie: j['kind'] == 'movie',
        show: j['show'] as String?,
        line: (j['line'] ?? '').toString(),
        logo: j['logo'] as String?,
        logoSubtitle: j['logo_subtitle'] as String?,
        overview: j['overview'] as String?,
        details: [for (final d in j['details'] as List? ?? const []) '$d'],
        cast: [
          for (final c in j['cast'] as List? ?? const [])
            PlayerPerson.fromJson(c as Map<String, dynamic>)
        ],
        facts: [
          for (final f in j['facts'] as List? ?? const [])
            PlayerFact.fromJson(f as Map<String, dynamic>)
        ],
        onScreen: {
          for (final e in (j['on_screen'] as Map? ?? const {}).entries)
            int.parse('${e.key}'): OnScreen.fromJson(e.value as Map<String, dynamic>)
        },
      );

  final String title;
  final bool isMovie;
  final String? show;
  final String line; // "Season 5 · Episode 1" / "1992"
  final String? logo;
  final String? logoSubtitle; // under a franchise-wide logo: "VIII · The Big Freeze"
  final String? overview;
  final List<String> details;
  final List<PlayerPerson> cast; // the ones worth asking about first
  final List<PlayerFact> facts;
  final Map<int, OnScreen> onScreen; // empty = this file was never scanned

  /// Who's in the picture at [t] seconds: the ones really seen first, then the
  /// ones who were there a moment ago and are again in a moment.
  List<int> onScreenAt(double t) => [
        for (final p in cast)
          if (onScreen[p.id]?.seenAt(t) ?? false) p.id,
        for (final p in cast)
          if (onScreen[p.id]?.nearAt(t) ?? false) p.id,
      ];
}

/// When one person is on screen (tools/onscreen/scan.py), in seconds.
class OnScreen {
  const OnScreen(this.seen, [this.near = const []]);

  factory OnScreen.fromJson(Map<String, dynamic> j) {
    List<(double, double)> read(Object? l) => [
          for (final r in l as List? ?? const [])
            (((r as List)[0] as num).toDouble(), (r[1] as num).toDouble())
        ];
    return OnScreen(read(j['seen']), read(j['near']));
  }

  final List<(double, double)> seen;
  final List<(double, double)> near;

  static bool _in(List<(double, double)> l, double t) => l.any((r) => t >= r.$1 && t < r.$2);
  bool seenAt(double t) => _in(seen, t);
  bool nearAt(double t) => !seenAt(t) && _in(near, t);
}

/// The panel's extra: what else each person is in, and facts about them.
class PlayerPeople {
  const PlayerPeople(this.alsoIn, this.facts);

  factory PlayerPeople.fromJson(Map<String, dynamic> j) => PlayerPeople({
        for (final e in (j['people'] as Map? ?? const {}).entries)
          int.parse('${e.key}'): [
            for (final t in (e.value as Map)['also_in'] as List? ?? const []) '$t'
          ],
      }, [
        for (final f in j['facts'] as List? ?? const [])
          PlayerFact.fromJson(f as Map<String, dynamic>)
      ]);

  final Map<int, List<String>> alsoIn;
  final List<PlayerFact> facts;
}
