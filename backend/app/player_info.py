"""What the player's own screen says about the title that's playing: who's in it,
what else they've been in, and a few facts. All from TMDB plus the library.

Only facts that are certain (dates, credits, what's on the shelf) are made here.
Trivia comes from <data_dir>/trivia: written ahead of time, title by title, each
one backed by a source (tools/trivia/README.md)."""

from __future__ import annotations

import asyncio
import json
import re
import time
from datetime import date
from pathlib import Path

import httpx

from .config import get_settings
from .metadata import TMDB_BASE

_PHOTO = "https://image.tmdb.org/t/p/h632"
_TTL = 86400.0
_cache: dict[str, tuple[float, dict]] = {}

# A guest star at least this well known goes ahead of the regulars: you know
# who plays the lead, "who is that guy?" is about the guest. Below it are
# "Visitation Guard #2" and friends, whom TMDB lists before Tim Meadows.
_KNOWN_GUEST = 1.5
# Playing themselves on a talk show or the news isn't "also in".
_NOT_A_ROLE = {10767, 10763}


async def _tmdb(client: httpx.AsyncClient, path: str, **params) -> dict | None:
    """One TMDB document, kept for a day. A failure isn't kept: ask again."""
    key = get_settings().tmdb_api_key
    if not key:
        return None
    name = f"{path}?{sorted(params.items())}"
    hit = _cache.get(name)
    if hit and time.monotonic() - hit[0] < _TTL:
        return hit[1]
    try:
        r = await client.get(f"{TMDB_BASE}{path}", params={"api_key": key, **params})
        r.raise_for_status()
        d = r.json()
    except (httpx.HTTPError, ValueError):
        return None
    if len(_cache) > 2000:
        _cache.clear()
    _cache[name] = (time.monotonic(), d)
    return d


def _client() -> httpx.AsyncClient:
    return httpx.AsyncClient(timeout=10)


def _character(text: str | None) -> str | None:
    out = re.sub(r"\s*\((uncredited|voice|archive footage)\)", "", text or "", flags=re.I)
    out = re.sub(r"^(self|himself|herself)\s*(-\s*|$)", "", out.strip(), flags=re.I)  # "Self - Host"
    return out.strip() or None


def _person(c: dict, guest: bool) -> dict:
    return {
        "id": c.get("id"),
        "name": c.get("name"),
        "character": _character(c.get("character")),
        "guest": guest,
        "voice": "(voice)" in (c.get("character") or "").lower(),
        "photo": f"{_PHOTO}{c['profile_path']}" if c.get("profile_path") else None,
    }


def order_cast(regulars: list[dict], guests: list[dict]) -> list[dict]:
    """Known guest stars, then the regulars as billed, then the small parts;
    anyone without a photo after the ones with."""
    seen: set = set()

    def once(people: list[dict]) -> list[dict]:
        out = []
        for c in people:
            if c.get("id") not in seen:
                seen.add(c.get("id"))
                out.append(c)
        return out

    def fame(c: dict) -> float:
        return c.get("popularity") or 0.0

    known = once(sorted((g for g in guests if fame(g) >= _KNOWN_GUEST), key=fame, reverse=True))
    main = once(sorted(regulars, key=lambda c: c.get("order", 999)))
    small = once(sorted(guests, key=fame, reverse=True))
    people = ([_person(c, True) for c in known] + [_person(c, False) for c in main]
              + [_person(c, True) for c in small])
    return sorted(people, key=lambda p: p["photo"] is None)  # stable


def _names(people: list[str]) -> str:
    people = list(dict.fromkeys(p for p in people if p))
    return people[0] if len(people) == 1 else f"{', '.join(people[:-1])} and {people[-1]}"


def _crew(crew: list[dict], *jobs: str) -> list[str]:
    return list(dict.fromkeys(c["name"] for c in crew if c.get("job") in jobs and c.get("name")))


def _long_date(iso: str | None) -> str | None:
    try:
        d = date.fromisoformat(iso or "")
    except ValueError:
        return None
    return f"{d:%B} {d.day}, {d.year}"


def _camera(crew: list[dict], music: bool = False) -> dict | None:
    """Who directed and wrote it, as one sentence."""
    parts = []
    if d := _crew(crew, "Director"):
        parts.append(f"directed by {_names(d)}")
    if w := _crew(crew, "Writer", "Screenplay", "Teleplay"):
        parts.append(f"written by {_names(w)}")
    if music and (m := _crew(crew, "Original Music Composer")):
        parts.append(f"music by {_names(m)}")
    if not parts:
        return None
    text = ", ".join(parts)
    return {"label": "BEHIND THE CAMERA", "text": f"{text[0].upper()}{text[1:]}."}


def show_fact(tv: dict) -> dict | None:
    first, last = (tv.get("first_air_date") or "")[:4], (tv.get("last_air_date") or "")[:4]
    name = tv.get("name")
    if not (name and first):
        return None
    over = tv.get("status") in ("Ended", "Canceled")
    n, seasons = tv.get("number_of_episodes") or 0, tv.get("number_of_seasons") or 0
    if over and last:
        text = f"{name} ran from {first} to {last}" if first != last else f"{name} ran in {first}"
    else:
        text = f"{name} has been on since {first}"
    if n > 1 and seasons > 1:
        text += f": {n} episodes over {seasons} seasons"
    elif n > 1:
        text += f": {n} episodes"
    if nets := [w.get("name") for w in tv.get("networks") or [] if w.get("name")]:
        text += f", on {_names(nets)}"
    text += "."
    if makers := [p.get("name") for p in tv.get("created_by") or [] if p.get("name")]:
        text += f" Created by {_names(makers)}."
    return {"label": "THE SHOW", "text": text}


def episode_fact(ep: dict, season: int) -> dict | None:
    """[season]: the number on the shelf (MythBusters goes by years there)."""
    aired = _long_date(ep.get("air_date"))
    if not aired:
        return None
    text = f"It first aired on {aired}."
    if 0 < season < 1900:
        if ep.get("episode_number") == 1:
            text = f"It opened Season {season} on {aired}."
        elif ep.get("episode_type") == "finale":
            text = f"The Season {season} finale. It first aired on {aired}."
    return {"label": "THIS EPISODE", "text": text}


async def episode_info(numbers: dict, season: int, last: int | None = None) -> dict:
    """Cast + facts for an episode TMDB files under [numbers]; [last] = the
    second half of a two-in-one file."""
    base = f"/tv/{numbers['tmdb_id']}"
    first = numbers["number"]
    wanted = range(first, last + 1) if last and first < last < first + 4 else [first]
    async with _client() as client:
        tv, *eps = await asyncio.gather(
            _tmdb(client, base),
            *(_tmdb(client, f"{base}/season/{numbers['season']}/episode/{n}",
                    append_to_response="credits") for n in wanted))
    eps = [e for e in eps if e]
    credits = [e.get("credits") or {} for e in eps]
    crew = [c for cr in credits for c in cr.get("crew") or []]
    facts = [episode_fact(eps[0], season) if eps else None, _camera(crew),
             show_fact(tv) if tv else None]
    return {
        "cast": order_cast([c for cr in credits for c in cr.get("cast") or []],
                           [c for cr in credits for c in cr.get("guest_stars") or []]),
        "facts": [f for f in facts if f],
    }


def _in_theaters(detail: dict) -> str | None:
    """The month it opened across the US. TMDB's own release_date can be the
    premiere or another country's, and its days can be off by one or so."""
    for country in (detail.get("release_dates") or {}).get("results") or []:
        if country.get("iso_3166_1") == "US":
            days = sorted((r.get("release_date") or "")[:10] for r in country.get("release_dates") or []
                          if r.get("type") == 3)
            try:
                return f"{date.fromisoformat(days[0]):%B %Y}" if days else None
            except ValueError:
                return None
    return None


async def movie_info(tmdb_id: int) -> dict:
    async with _client() as client:
        d = await _tmdb(client, f"/movie/{tmdb_id}", append_to_response="credits,release_dates") or {}
    credits = d.get("credits") or {}
    opened = _in_theaters(d)
    facts = [{"label": "THIS MOVIE", "text": f"It opened in US theaters in {opened}."} if opened else None,
             _camera(credits.get("crew") or [], music=True)]
    return {"cast": order_cast(credits.get("cast") or [], []), "facts": [f for f in facts if f]}


def also_in(credits: list[dict], skip: set[tuple[str, int]]) -> list[dict]:
    """Someone's roles, the ones you'd know them from first: how many people
    rated the title, scaled by how much of it they're in."""
    best: dict[tuple[str, int], tuple[float, str]] = {}
    for c in credits:
        kind, tid = c.get("media_type"), c.get("id")
        title = c.get("title") or c.get("name")
        if kind not in ("movie", "tv") or not tid or not title or (kind, tid) in skip:
            continue
        if _NOT_A_ROLE & set(c.get("genre_ids") or []) or re.search(
                r"\b(self|himself|herself|themselves)\b", c.get("character") or "", re.I):
            continue
        if kind == "movie":
            share = 1 / (1 + (c.get("order") if c.get("order") is not None else 20) / 6)
        else:
            share = min(1.0, (c.get("episode_count") or 1) / 10)
        score = (c.get("vote_count") or 0) * share
        if (kind, tid) not in best or score > best[(kind, tid)][0]:
            best[(kind, tid)] = (score, title)
    ranked = sorted(best.items(), key=lambda kv: -kv[1][0])
    # A part of the show, not a visit: one Family Guy episode doesn't mean it's
    # one of the episodes on the shelf.
    regular = {("tv", c.get("id")) for c in credits
               if c.get("media_type") == "tv" and (c.get("episode_count") or 0) >= 10}
    return [{"kind": k, "tmdb_id": t, "title": title, "sure": k == "movie" or (k, t) in regular}
            for (k, t), (_, title) in ranked]


async def people(ids: list[int], skip: set[tuple[str, int]],
                 shelf: dict[tuple[str, int], str]) -> dict[int, dict]:
    """For each person: `also_in` (three titles) and `library` (theirs that are
    on the [shelf], by the library's own titles). Unanswered ones are left out."""
    gate = asyncio.Semaphore(8)
    async with _client() as client:
        async def one(pid: int) -> dict | None:
            async with gate:
                return await _tmdb(client, f"/person/{pid}/combined_credits")
        got = await asyncio.gather(*(one(p) for p in ids))
    out = {}
    for pid, d in zip(ids, got):
        if d is None:
            continue
        roles = also_in(d.get("cast") or [], skip)
        out[pid] = {
            "also_in": [r["title"] for r in roles[:3]],
            "library": list(dict.fromkeys(
                shelf[(r["kind"], r["tmdb_id"])] for r in roles
                if r["sure"] and (r["kind"], r["tmdb_id"]) in shelf))[:4],
        }
    return out


async def photos(cast: list[dict]) -> list[dict]:
    """Every photo TMDB has of each person who can be SEEN in it (not just
    heard): what tools/onscreen/scan.py looks for. More photos find more:
    57% of the clear faces in Jurassic Park with one each, 71% with all."""
    seen = [p for p in cast if p["id"] and not p["voice"]]
    gate = asyncio.Semaphore(8)
    async with _client() as client:
        async def one(p: dict) -> dict:
            async with gate:
                d = await _tmdb(client, f"/person/{p['id']}/images") or {}
            urls = [f"{_PHOTO}{i['file_path']}" for i in d.get("profiles") or [] if i.get("file_path")]
            return {"id": p["id"], "name": p["name"],
                    "photos": list(dict.fromkeys(u for u in [p["photo"], *urls] if u))[:12]}
        return [p for p in await asyncio.gather(*(one(p) for p in seen)) if p["photos"]]


def _on_screen_file(file_id: int) -> Path:
    return Path(get_settings().data_dir) / "onscreen" / f"{file_id}.json"


def on_screen(file_id: int) -> dict:
    """Who's on screen when, by TMDB person: {"seen": [[from, to], ...],
    "near": [...]}, in seconds of THIS file. Empty = never scanned."""
    try:
        return json.loads(_on_screen_file(file_id).read_text("utf-8")).get("people") or {}
    except (OSError, ValueError):
        return {}


def save_on_screen(file_id: int, people: dict) -> None:
    path = _on_screen_file(file_id)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps({"people": people}), "utf-8")
    tmp.replace(path)


def _trivia_dir() -> Path:
    return Path(get_settings().data_dir) / "trivia"


def _read(path: Path) -> dict:
    try:
        d = json.loads(path.read_text("utf-8"))
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def _write(path: Path, d: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(d, ensure_ascii=False, indent=1), "utf-8")
    tmp.replace(path)


def trivia_key(movie_tmdb: int | None = None, episode: dict | None = None) -> str | None:
    """One per title, not per file: every cut of a film shares its trivia."""
    if movie_tmdb:
        return f"movie-{movie_tmdb}"
    if episode:
        return f"tv-{episode['tmdb_id']}-{episode['season']}-{episode['number']}"
    return None


def save_trivia(key: str, facts: list[dict], first: list[int], names: dict[int, str]) -> None:
    """[names] are for everyone's titles (TMDB goes by "Melissa Gallo")."""
    _write(_trivia_dir() / f"{key}.json", {"facts": facts, "first": first})
    if names:
        path = _trivia_dir() / "names.json"
        _write(path, {**_read(path), **{str(k): v for k, v in names.items()}})


def with_trivia(key: str | None, out: dict) -> dict:
    """The trivia ahead of the plain facts, people by the name they go by, and
    the ones it's about up front."""
    names = _read(_trivia_dir() / "names.json")
    mine = _read(_trivia_dir() / f"{key}.json") if key else {}
    cast = [{**p, "name": names.get(str(p["id"]), p["name"])} for p in out["cast"]]
    first = mine.get("first") or []
    cast.sort(key=lambda p: first.index(p["id"]) if p["id"] in first else len(first))  # stable
    facts = [{"label": f["label"], "text": f["text"]} for f in mine.get("facts") or []]
    return {**out, "cast": cast, "facts": facts + out["facts"]}


def shelf_facts(cast: list[dict], who: dict[int, dict]) -> list[dict]:
    """"You also have him in ...": the first three people it's true for."""
    out = []
    for p in cast:
        titles = (who.get(p["id"]) or {}).get("library") or []
        if titles:
            out.append({"label": (p["name"] or "").upper(),
                        "text": f"You also have {_names(titles[:3])} on the shelf."})
        if len(out) == 3:
            break
    return out
