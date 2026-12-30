"""The player screen's cast and facts. The real code; only TMDB is faked, with
the numbers it really returned for Brooklyn Nine-Nine S5E1 (2026-12-28)."""
import asyncio
from types import SimpleNamespace as NS

import pytest

from app import player_info as pi
from app.api import player_info as api


def _c(pid, name, character, popularity=1.0, order=0, photo=True, **kw):
    return {"id": pid, "name": name, "character": character, "popularity": popularity,
            "order": order, "profile_path": f"/{pid}.jpg" if photo else None, **kw}


REGULARS = [_c(1, "Andy Samberg", "Jake Peralta", 6, 0), _c(5, "Stephanie Beatriz", "Rosa Diaz", 9, 4)]
GUESTS = [_c(38560, "Lou Diamond Phillips", "Jeff Romero", 4.9, 554),
          _c(20, "Sarah Chaney", "Visitation Guard #2", 0.4, 638),
          _c(21, "Mariano Mendoza", "Muscular Inmate (uncredited)", 0.6, 644),
          _c(18271, "Toby Huss", "Warden Granville", 2.0, 646),
          _c(51857, "Tim Meadows", "Caleb John Gosche", 1.7, 1265)]
TV = {"name": "Brooklyn Nine-Nine", "first_air_date": "2013-09-17", "last_air_date": "2021-09-16",
      "status": "Ended", "number_of_episodes": 152, "number_of_seasons": 8,
      "networks": [{"name": "NBC"}, {"name": "FOX"}],
      "created_by": [{"name": "Daniel J. Goor"}, {"name": "Michael Schur"}]}
EP = {"air_date": "2017-09-26", "episode_number": 1, "episode_type": "standard",
      "credits": {"cast": REGULARS, "guest_stars": GUESTS,
                  "crew": [{"job": "Writer", "name": "Luke Del Tredici"},
                           {"job": "Story Editor", "name": "Carly Hallam Tosh"},
                           {"job": "Director", "name": "Tristram Shapeero"}]}}


@pytest.fixture()
def tmdb(monkeypatch):
    docs, asked = {}, []

    async def fake(_client, path, **_params):
        asked.append(path)
        return docs.get(path)

    monkeypatch.setattr(pi, "_tmdb", fake)
    docs["/tv/48891"] = TV
    docs["/tv/48891/season/5/episode/1"] = EP
    return NS(docs=docs, asked=asked)


def _episode(season=5, last=None):
    return asyncio.run(pi.episode_info({"tmdb_id": 48891, "season": 5, "number": 1}, season, last))


def test_known_guests_then_regulars_then_the_small_parts(tmdb):
    assert [p["name"] for p in _episode()["cast"]] == [
        "Lou Diamond Phillips", "Toby Huss", "Tim Meadows", "Andy Samberg", "Stephanie Beatriz",
        "Mariano Mendoza", "Sarah Chaney"]


def test_characters_lose_their_footnotes_and_photoless_go_last():
    got = pi.order_cast([_c(1, "A", "Lead", photo=False), _c(2, "B", "Simba (voice)", order=1)], [])
    assert [(p["name"], p["character"]) for p in got] == [("B", "Simba"), ("A", "Lead")]


def test_a_regular_also_listed_as_guest_shows_once():
    both = _c(1, "Andy Samberg", "Jake", 6)
    assert len(pi.order_cast([both], [both])) == 1


def test_facts_are_dates_and_credits(tmdb):
    facts = {f["label"]: f["text"] for f in _episode()["facts"]}
    assert facts["THIS EPISODE"] == "It opened Season 5 on September 26, 2017."
    assert facts["BEHIND THE CAMERA"] == "Directed by Tristram Shapeero, written by Luke Del Tredici."
    assert facts["THE SHOW"] == ("Brooklyn Nine-Nine ran from 2013 to 2021: 152 episodes over 8 seasons, "
                                 "on NBC and FOX. Created by Daniel J. Goor and Michael Schur.")


def test_a_year_season_never_claims_a_season_opener(tmdb):
    assert _episode(season=2017)["facts"][0]["text"] == "It first aired on September 26, 2017."


def test_two_episodes_in_one_file_merge_their_casts(tmdb):
    tmdb.docs["/tv/48891/season/5/episode/2"] = {
        "credits": {"guest_stars": [_c(99, "Someone New", "Guard", 3.0)]}}
    names = [p["name"] for p in _episode(last=2)["cast"]]
    assert "Someone New" in names and names.count("Andy Samberg") == 1


def test_no_answer_from_tmdb_is_an_empty_list_not_an_error(tmdb):
    tmdb.docs.clear()
    assert _episode() == {"cast": [], "facts": []}


PHILLIPS = [  # as TMDB returned them
    {"media_type": "tv", "id": 1434, "name": "Family Guy", "character": "Tribe Leader (voice)", "vote_count": 5293, "episode_count": 1},
    {"media_type": "tv", "id": 48891, "name": "Brooklyn Nine-Nine", "character": "Jeff Romero", "vote_count": 4333, "episode_count": 2},
    {"media_type": "movie", "id": 10684, "title": "Courage Under Fire", "character": "Monfriez", "vote_count": 1131, "order": 2},
    {"media_type": "movie", "id": 11967, "title": "Young Guns", "character": "Chavez", "vote_count": 1118, "order": 2},
    {"media_type": "tv", "id": 1, "name": "The View", "character": "Self - Guest", "vote_count": 90000, "episode_count": 30},
    {"media_type": "tv", "id": 2, "name": "Late Show", "character": "", "genre_ids": [10767], "vote_count": 90000, "episode_count": 30},
]


def test_also_in_prefers_real_roles_and_leaves_out_this_show():
    got = [r["title"] for r in pi.also_in(PHILLIPS, {("tv", 48891)})]
    assert got == ["Courage Under Fire", "Young Guns", "Family Guy"]


def test_hosts_are_hosts():
    got = pi.order_cast([_c(1, "Adam Savage", "Self - Host"), _c(2, "Guest", "Self", order=1)], [])
    assert [p["character"] for p in got] == ["Host", None]


def _opened(*us):
    d = {"release_date": "1992-11-15", "credits": {},
         "release_dates": {"results": [{"iso_3166_1": "US", "release_dates": [
             {"type": t, "release_date": f"{day}T00:00:00.000Z"} for t, day in us]}]}}
    return d


def test_a_movies_date_is_its_us_opening_not_the_premiere(tmdb):
    tmdb.docs["/movie/772"] = _opened((1, "1992-11-15"), (3, "1992-11-20"), (4, "2010-01-01"))
    assert asyncio.run(pi.movie_info(772))["facts"] == [
        {"label": "THIS MOVIE", "text": "It opened in US theaters in November 1992."}]


def test_no_us_opening_means_no_date_at_all(tmdb):
    tmdb.docs["/movie/772"] = _opened((1, "1992-11-15"))
    assert asyncio.run(pi.movie_info(772))["facts"] == []


def test_one_episode_of_a_show_is_not_on_the_shelf_for_sure(tmdb):
    tmdb.docs["/person/38560/combined_credits"] = {"cast": PHILLIPS}
    who = asyncio.run(pi.people([38560], set(), {("tv", 1434): "Family Guy", ("movie", 11967): "Young Guns"}))
    assert who[38560]["library"] == ["Young Guns"]


def test_people_know_whats_on_the_shelf(tmdb):
    tmdb.docs["/person/38560/combined_credits"] = {"cast": PHILLIPS}
    who = asyncio.run(pi.people([38560, 1], {("tv", 48891)}, {("movie", 11967): "Young Guns"}))
    assert who[38560]["library"] == ["Young Guns"]
    assert 1 not in who  # TMDB didn't answer for him
    facts = pi.shelf_facts([{"id": 1, "name": "Andy Samberg"}, {"id": 38560, "name": "Lou Diamond Phillips"}], who)
    assert facts == [{"label": "LOU DIAMOND PHILLIPS", "text": "You also have Young Guns on the shelf."}]


def test_photos_leave_out_voices_and_the_photoless(tmdb):
    tmdb.docs["/person/1/images"] = {"profiles": [{"file_path": "/1.jpg"}, {"file_path": "/young.jpg"}]}
    cast = pi.order_cast([_c(1, "Joseph Mazzello", "Tim"), _c(2, "Greg Burson", "Mr. D.N.A. (voice)"),
                          _c(3, "Cameron Thor", "Dodgson", photo=False)], [])
    got = asyncio.run(pi.photos(cast))
    assert [p["name"] for p in got] == ["Joseph Mazzello"]
    assert [u.rsplit("/", 1)[1] for u in got[0]["photos"]] == ["1.jpg", "young.jpg"]


def test_a_scan_is_kept_per_file(tmp_path, monkeypatch):
    monkeypatch.setattr(pi, "get_settings", lambda: NS(data_dir=str(tmp_path), tmdb_api_key=""))
    assert pi.on_screen(7) == {}
    body = api.OnScreen(people={62861: {"seen": [[43, 85]], "near": [[85, 89]]}})
    file = NS(id=7, movie_id=None, episode_id=None)
    assert asyncio.run(api.set_on_screen(7, body, _Session(file))) == {"people": 1}
    assert pi.on_screen(7)["62861"]["seen"] == [[43, 85]]
    got = asyncio.run(api.player_info(7, _Session(file)))
    assert got["on_screen"]["62861"]["near"] == [[85, 89]]
    assert pi.on_screen(8) == {}


def test_sightings_become_stretches():
    import importlib.util
    from pathlib import Path
    path = Path(__file__).resolve().parents[2] / "tools/onscreen/scan.py"
    spec = importlib.util.spec_from_file_location("scan", path)
    scan = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(scan)
    # 10-14 seen, a 4 s gap filled, 18; 40 is another scene
    assert scan.ranges([10, 12, 14, 18, 40]) == {
        "seen": [[9, 15], [17, 19], [39, 41]], "near": [[15, 17]]}
    assert scan.ranges([0]) == {"seen": [[0, 1]], "near": []}


class _Session:
    def __init__(self, *rows):
        self.rows = list(rows)

    async def scalar(self, _stmt):
        return self.rows.pop(0)


def test_the_endpoint_describes_the_playing_episode(tmdb, monkeypatch):
    async def logo(_id):
        return "https://x/logo.png"

    monkeypatch.setattr(api, "get_show_logo", logo)
    show = NS(id=1, title="Brooklyn Nine-Nine", tmdb_id=48891, season_map=None, overview="",
              certification="TV-14", genres=["Comedy", "Crime"])
    ep = NS(id=1, show_id=1, show=show, season_number=5, episode_number=1, episode_end=None,
            title="The Big House (1)", overview="Behind bars.", runtime=22, air_date="2017-09-26")
    got = asyncio.run(api.player_info(9167, _Session(NS(id=9167, movie_id=None, episode_id=1), ep)))
    assert (got["title"], got["line"], got["logo"]) == (
        "The Big House (1)", "Season 5 · Episode 1", "https://x/logo.png")
    assert got["details"] == ["TV-14", "22 min", "Comedy, Crime"]
    assert got["cast"][0]["name"] == "Lou Diamond Phillips"


def test_an_unmatched_file_still_answers(tmdb):
    got = asyncio.run(api.player_info(1, _Session(NS(id=1, movie_id=None, episode_id=None))))
    assert got["cast"] == [] and got["facts"] == [] and got["title"] is None


def test_trivia_leads_and_the_couple_moves_up(tmp_path, monkeypatch):
    monkeypatch.setattr(pi, "get_settings", lambda: NS(data_dir=str(tmp_path), tmdb_api_key=""))
    out = {"cast": [{"id": 1331652, "name": "Allison Tolman"}, {"id": 62861, "name": "Andy Samberg"},
                    {"id": 1220767, "name": "Melissa Gallo"}, {"id": 144820, "name": "David Fumero"}],
           "facts": [{"label": "THIS EPISODE", "text": "It first aired on April 8, 2018."}]}
    key = pi.trivia_key(episode={"tmdb_id": 48891, "season": 5, "number": 15})
    assert pi.with_trivia(key, out) == out  # nothing written yet: as it was
    pi.save_trivia(key, [{"label": "MARRIED IN REAL LIFE", "text": "They are.", "source": "wikidata Q6812701"}],
                   [144820, 1220767], {1220767: "Melissa Fumero"})
    got = pi.with_trivia(key, out)
    assert [p["name"] for p in got["cast"]] == ["David Fumero", "Melissa Fumero", "Allison Tolman", "Andy Samberg"]
    assert got["facts"] == [{"label": "MARRIED IN REAL LIFE", "text": "They are."}, *out["facts"]]
    # her name is right in every other episode too, but nothing else changes there
    other = pi.with_trivia(pi.trivia_key(episode={"tmdb_id": 48891, "season": 5, "number": 14}), out)
    assert [p["name"] for p in other["cast"]] == ["Allison Tolman", "Andy Samberg", "Melissa Fumero", "David Fumero"]
    assert other["facts"] == out["facts"]


def test_every_cut_of_a_film_shares_its_trivia_and_names_add_up(tmp_path, monkeypatch):
    monkeypatch.setattr(pi, "get_settings", lambda: NS(data_dir=str(tmp_path), tmdb_api_key=""))
    assert pi.trivia_key(329) == "movie-329"
    assert pi.trivia_key() is None
    pi.save_trivia("movie-329", [], [], {1: "One"})
    pi.save_trivia("movie-1", [], [], {2: "Two"})
    assert pi._read(tmp_path / "trivia" / "names.json") == {"1": "One", "2": "Two"}


def test_a_fact_needs_a_source():
    with pytest.raises(ValueError):
        api.Trivia(facts=[{"label": "CASTING", "text": "Somebody said so.", "source": ""}])
