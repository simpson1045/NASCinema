"""Online subtitle search for TV episodes.

An episode's search used to go out with no show, season or number, so it came
back empty (2026-12-27). These run the real search/rank/numbering code; only
the two network calls (OpenSubtitles, TMDB) are faked.
"""
import asyncio
from types import SimpleNamespace as NS

import pytest

from app import opensubtitles as osub
from app import shows_scanner as sc
from app.api import subtitles as api


@pytest.fixture()
def asked(monkeypatch):
    """Every query sent to OpenSubtitles; answers nothing."""
    sent = []

    async def query(_client, params):
        sent.append(params)
        return []

    monkeypatch.setattr(osub, "_query", query)
    monkeypatch.setattr(osub, "get_settings", lambda: NS(opensubtitles_api_key="k"))
    monkeypatch.setattr(api, "get_settings", lambda: NS(opensubtitles_api_key="k"))
    monkeypatch.setattr(osub, "compute_moviehash", lambda _p: None)
    return sent


def _show(**kw):
    return NS(**{"title": "Brooklyn Nine-Nine", "tmdb_id": 48891, "season_map": None, **kw})


def _ep(show, season, number, title=None, air_date=None):
    return NS(id=1, show=show, season_number=season, episode_number=number,
              title=title, air_date=air_date)


class _Session:
    """Hands out rows in the order the endpoint asks for them."""

    def __init__(self, *rows):
        self.rows = list(rows)

    async def scalar(self, _stmt):
        return self.rows.pop(0)


def _search(*rows):
    return asyncio.run(api.search_subtitles(1, "en", _Session(*rows)))


def _file(**kw):
    return NS(**{"id": 1, "movie_id": None, "episode_id": 1, "height": 1080,
                 "path": "/shows/x/x.Bluray-1080p.mkv", **kw})


def test_episode_is_searched_by_show_season_and_number(asked):
    _search(_file(), _ep(_show(), 4, 16))
    assert len(asked) == 1
    assert (asked[0]["parent_tmdb_id"], asked[0]["season_number"], asked[0]["episode_number"]) == (48891, 4, 16)
    assert "query" not in asked[0]


def test_movie_search_is_unchanged(asked):
    _search(_file(movie_id=5, episode_id=None), NS(title="Elf", year=2003))
    assert asked == [{"languages": "en", "order_by": "download_count", "query": "Elf", "year": 2003}]


def test_show_without_a_tmdb_id_goes_by_name(asked):
    _search(_file(), _ep(_show(title="The Censored Eleven", tmdb_id=None), 1, 3))
    assert asked[0]["query"] == "The Censored Eleven"
    assert (asked[0]["season_number"], asked[0]["episode_number"]) == (1, 3)


def test_never_asks_for_just_any_subtitle(asked):
    _search(_file(episode_id=None))  # an extra: no movie, no episode
    assert asked == []


def test_merged_show_uses_the_revivals_id_and_season(asked):
    whose = _show(title="Whose Line Is It Anyway?", tmdb_id=61018,
                  season_map=[[1, 61018, 0], [9, 64978, -8]])
    _search(_file(), _ep(whose, 10, 2))
    assert (asked[0]["parent_tmdb_id"], asked[0]["season_number"]) == (64978, 2)


@pytest.fixture()
def mythbusters(monkeypatch):
    seasons = [
        (6, {"air_date": "2008-01-16", "episodes": {
            1: {"title": "Special 1", "air_date": "2008-01-16"}}}),
        (7, {"air_date": "2009-04-08", "episodes": {
            1: {"title": "Demolition Derby", "air_date": "2009-04-08"},
            2: {"title": "Special 1", "air_date": "2009-04-15"}}}),
    ]

    async def all_seasons(_cache, _id):
        return seasons

    monkeypatch.setattr(sc, "_all_tmdb_seasons", all_seasons)
    monkeypatch.setattr(sc, "_numbers_cache", {})
    return _show(title="MythBusters", tmdb_id=1428)


def _numbers(show, ep):
    return asyncio.run(sc.tmdb_episode_numbers(show, ep))


def test_year_season_becomes_tmdbs_season(mythbusters):
    got = _numbers(mythbusters, _ep(mythbusters, 2009, 1, "Demolition Derby", "2009-04-08"))
    assert got == {"tmdb_id": 1428, "season": 7, "number": 1}


def test_a_repeated_title_is_settled_by_the_air_date(mythbusters):
    got = _numbers(mythbusters, _ep(mythbusters, 2009, 9, "Special 1", "2009-04-15"))
    assert (got["season"], got["number"]) == (7, 2)


def test_year_season_without_a_match_is_not_guessed(mythbusters):
    assert _numbers(mythbusters, _ep(mythbusters, 2009, 40, "Nothing Like It", None)) is None


def _r(release, downloads=1000, sdh=False, trusted=False):
    return {"release": release, "downloads": downloads, "hearing_impaired": sdh,
            "from_trusted": trusted, "fps": None, "machine_translated": False}


# What OpenSubtitles really returned for Brooklyn Nine-Nine S4E16.
def _moo_moo():
    return [
        _r("Brooklyn.Nine-Nine.S04E16.HDTV.x264-SVA", 21833, trusted=True),
        _r("Brooklyn.Nine-Nine.S04E16.HDTV.x264-SVA", 51789, sdh=True, trusted=True),
        _r("Brooklyn.Nine.Nine.S04E16.Moo.Moo.1080p.BluRay.DDP5.1.H.264-BTN-NHI", 4593, trusted=True),
        _r("Brooklyn.Nine.Nine.S04E16.Moo.Moo.1080p.BluRay.DDP5.1.H.264-BTN", 2039, sdh=True, trusted=True),
        _r("Brooklyn Nine-Nine S04E16 1080p Amazon WEBRip DD+ 5.1 x264-TrollHD.mkv", 36331),
    ]


def test_bluray_file_ranks_disc_and_web_over_tv_recordings_sdh_first():
    got = osub.rank(_moo_moo(), file_height=1080, file_name="B99 - S04E16 Bluray-1080p.mkv")
    names = [r["release"] for r in got]
    assert names[0].endswith("H.264-BTN")       # Blu-ray, SDH
    assert names[1].endswith("BTN-NHI")         # Blu-ray, plain
    assert "WEBRip" in names[2]
    assert all("HDTV" in n for n in names[3:])
    assert "TV recording" in got[3]["tags"]


def test_a_tv_recording_file_ranks_tv_recordings_first():
    got = osub.rank(_moo_moo(), file_height=720, file_name="B99.S04E16.HDTV.720p.mkv")
    assert "HDTV" in got[0]["release"]


def test_sdh_never_beats_a_better_fit():
    # Lion King II (2026-10-02): the popular VHS-era SDH file was 15-45 s off.
    got = osub.rank([_r("Lion.King.II.VHSRip.SDH", 90000, sdh=True, trusted=True),
                     _r("Lion.King.II.1080p.BluRay", 50)],
                    file_height=1080, title="The Lion King II")
    assert "BluRay" in got[0]["release"]
