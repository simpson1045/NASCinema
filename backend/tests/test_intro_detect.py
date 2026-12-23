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


def test_show_options(tmp_path, monkeypatch):
    monkeypatch.setattr(D, "intros_dir", lambda: tmp_path)
    assert D.show_options(3) == {}
    (tmp_path / "options.json").write_text(json.dumps({"3": {"common": True}, "21": {"after": 15}}))
    assert D.show_options(3) == {"common": True}
    assert D.show_options(21)["after"] == 15
    (tmp_path / "options.json").write_text("not json")
    assert D.show_options(3) == {}
