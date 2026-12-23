"""Skip Intro detection: choosing between partner matches, and the queue rules."""
import json

from app import intro_detect as D


def test_as_intro_length_limits():
    # 100 items * 0.1238 s = 12.4 s -> an intro; 20 items = 2.5 s -> too short
    assert D.as_intro((100, 0, 99, 0)) == (0.0, 12.38)
    assert D.as_intro((20, 0, 19, 0)) is None
    assert D.as_intro(None) is None


def test_pick_longest_by_default():
    hits = [((60.0, 72.0), 1), ((60.0, 92.0), 2), ((60.0, 80.0), 3)]
    (s, e), other = D.pick_intro(hits, common=False)
    assert (s, e, other) == (60.0, 92.0, 2)  # the full theme, not the first match


def test_common_keeps_the_gag_out():
    # Animaniacs: one neighbour shares this episode's gag line (67 s), the rest stop before it
    hits = [((63.4, 130.9), 1), ((63.4, 124.8), 2), ((63.6, 124.6), 3)]
    (s, e), other = D.pick_intro(hits, common=True)
    assert (s, e) == (63.6, 124.6)
    assert other == "1+2+3"


def test_common_ignores_a_stray_match_elsewhere():
    hits = [((63.0, 124.0), 1), ((63.5, 125.0), 2), ((300.0, 312.0), 3)]
    (s, e), _ = D.pick_intro(hits, common=True)
    assert (s, e) == (63.5, 124.0)


def test_enqueue_rules(tmp_path, monkeypatch):
    monkeypatch.setattr(D, "intros_dir", lambda: tmp_path)
    monkeypatch.setattr(D, "_run", lambda: None)  # don't actually fingerprint anything
    (tmp_path / "options.json").write_text(json.dumps({"50": {"skip": True}}))
    files = [(1, 10, "/a.mkv"), (2, 11, "/b.mkv")]
    assert D.enqueue(50, 1, files).startswith("skipped")          # Whose Line
    assert D.enqueue(7, 0, files).startswith("skipped")           # specials
    assert D.enqueue(7, 3, files[:1]).startswith("skipped")       # nothing to compare with
    assert D.enqueue(7, 3, files) == "queued"
    assert D.enqueue(7, 3, files) == "already queued"
    D._queued.clear()


def _noise(seed, n):
    import random
    r = random.Random(seed)
    return [r.getrandbits(32) for _ in range(n)]


LOGO = _noise(1, 100)    # 12.4 s every file opens with
THEME = _noise(2, 120)   # 14.9 s theme


def _file(seed, theme_at=None, n=3000):
    fp = LOGO + _noise(seed, n - len(LOGO))
    if theme_at is not None:
        fp[theme_at:theme_at + len(THEME)] = THEME
    return fp


def test_logo_end_only_at_the_top():
    assert D.logo_end(_file(10), _file(11)) == 12.38
    late = _noise(12, 200) + LOGO + _noise(13, 200)
    late2 = _noise(14, 200) + LOGO + _noise(15, 200)
    assert D.logo_end(late, late2) is None  # shared, but not where a logo sits


def test_wide_finds_a_theme_only_distant_episodes_share(tmp_path, monkeypatch):
    # The theme is only in episodes 1 and 4; 1's neighbours (2, 3) don't have it.
    fps = {101: _file(20, theme_at=400), 102: _file(21), 103: _file(22),
           104: _file(23, theme_at=520)}
    monkeypatch.setattr(D, "intros_dir", lambda: tmp_path)
    monkeypatch.setattr(D, "fingerprint", lambda path: fps[int(path)])
    files = [(i - 100, i, str(i)) for i in fps]

    st = D.detect_season(files, after=15, log=lambda m: None)
    assert not (tmp_path / "101.json").exists() and st["none"] >= 1

    st = D.detect_season(files, after=15, wide=True, logo=True, log=lambda m: None)
    intro = json.loads((tmp_path / "101.json").read_text())
    assert abs(intro["start"] - 400 * D.ITEM) < 0.2
    assert abs(intro["end"] - intro["start"] - 120 * D.ITEM) < 0.3
    assert json.loads((tmp_path / "101.start.json").read_text())["start"] == 12.38
    assert st["logo"] == 4


def test_show_options(tmp_path, monkeypatch):
    monkeypatch.setattr(D, "intros_dir", lambda: tmp_path)
    assert D.show_options(3) == {}
    (tmp_path / "options.json").write_text(json.dumps({"3": {"common": True}, "21": {"after": 15}}))
    assert D.show_options(3) == {"common": True}
    assert D.show_options(21)["after"] == 15
    (tmp_path / "options.json").write_text("not json")
    assert D.show_options(3) == {}
