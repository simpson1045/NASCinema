"""Christmas curated tile: who gets tagged, and when it shows (2026-12-12)."""
from datetime import date

from app.api.movies import christmas_season
from app.metadata import universes


def _detail(tid, kws=(), comps=(), genres=()):
    return {"id": tid,
            "keywords": {"keywords": [{"id": k} for k in kws]},
            "production_companies": [{"id": c} for c in comps],
            "genres": [{"id": g} for g in genres]}


def test_christmas_keyword_tags():
    assert "christmas" in universes(_detail(10719, kws=[1991, 193048, 207317]))  # Elf
    assert "christmas" in universes(_detail(1, kws=[260365]))  # christmas eve


def test_die_hard_is_a_christmas_movie():
    # Only "christmas party"/"christmas spirit" on TMDB — in by Matt's ruling.
    assert "christmas" in universes(_detail(562, kws=[1441, 193048]))


def test_loose_keywords_alone_dont_count():
    assert "christmas" not in universes(_detail(2, kws=[1441, 193048]))


def test_other_tiles_unchanged():
    assert universes(_detail(3, comps=[3], kws=[207317])) == ["pixar", "christmas"]


def test_season_window():
    assert christmas_season(date(2026, 12, 1))
    assert christmas_season(date(2026, 12, 31))
    assert christmas_season(date(2027, 1, 6))
    assert not christmas_season(date(2027, 1, 7))
    assert not christmas_season(date(2026, 11, 30))
