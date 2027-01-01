"""TMDB metadata lookup. Degrades gracefully: with no API key it returns None
and the scanner falls back to the parsed filename."""

from __future__ import annotations

import asyncio

from difflib import SequenceMatcher

import httpx

from .config import get_settings

TMDB_BASE = "https://api.themoviedb.org/3"


def _confidence(parsed_title: str, tmdb_title: str) -> float:
    a = parsed_title.strip().lower()
    b = (tmdb_title or "").strip().lower()
    if not a or not b:
        return 0.0
    return round(SequenceMatcher(None, a, b).ratio(), 3)


def _norm(s: str) -> str:
    return "".join(c for c in (s or "").lower() if c.isalnum())


def _pick(results: list[dict], title: str, year: int | None) -> dict:
    """Choose the TMDB result that IS this movie, not just the first/most
    popular: an exact (punctuation-blind) title match wins, then the release
    year, then TMDB's own order. "Jurassic World" must not become "Jurassic
    World Rebirth"; "...Deathly Hallows Part 2" must not become Part 1."""
    want = _norm(title)

    def score(i_r: tuple[int, dict]) -> tuple:
        i, r = i_r
        names = {_norm(r.get("title", "")), _norm(r.get("original_title", ""))}
        released = (r.get("release_date") or "")[:4]
        return (
            want in names,
            bool(year) and released == str(year),
            -i,
        )

    return max(enumerate(results), key=score)[1]


# Curated franchise tiles: id (negative, so it never clashes with a TMDB
# collection id) -> (key, name, TMDB company whose logo the tile uses, or
# None = no logo, the apps print the name).
CURATED = {
    -1: ("mcu", "Marvel Cinematic Universe", 420),     # Marvel Studios
    -2: ("disney-animation", "Disney Animation", 6125),  # Walt Disney Animation Studios
    -3: ("pixar", "Pixar", 3),
    -4: ("christmas", "Christmas", None),  # seasonal: shown Dec 1 – Jan 6 only
}
# Christmas: TMDB keywords "christmas", "santa claus", "christmas eve" (not
# "christmas party"/"christmas spirit" alone — too loose), plus Matt's picks.
_CHRISTMAS_KEYWORDS = {207317, 1991, 260365}
_CHRISTMAS_EXTRA = {562}   # Die Hard — "fuck it, add Die Hard" (Matt, 2026-12-12)
_NOT_CHRISTMAS: set[int] = set()
_MCU_KEYWORD = 180547          # "marvel cinematic universe (mcu)" (Venom etc. lack it)
_PIXAR = 3
_DISNEY_ANIMATION = {6125, 2, 3166}  # WDAS; Walt Disney Pictures/Productions (the
                                     # classics are filed under those on TMDB)
_DISNEYTOON = 5391             # direct-to-video sequels — not the canon
# Photoreal "live-action" remakes TMDB files under Animation: not the canon.
_NOT_DISNEY_ANIMATION = {420818, 762509}  # The Lion King (2019), Mufasa (2024)


def universes(detail: dict) -> list[str]:
    """Which curated tiles a TMDB movie detail (with ?append_to_response=
    keywords) belongs to."""
    comps = {c.get("id") for c in detail.get("production_companies") or []}
    kws = {k.get("id") for k in (detail.get("keywords") or {}).get("keywords", [])}
    animated = any(g.get("id") == 16 for g in detail.get("genres") or [])
    out = []
    if _MCU_KEYWORD in kws:
        out.append("mcu")
    if _PIXAR in comps:
        out.append("pixar")
    elif (animated and comps & _DISNEY_ANIMATION and _DISNEYTOON not in comps
          and detail.get("id") not in _NOT_DISNEY_ANIMATION):
        out.append("disney-animation")
    tid = detail.get("id")
    if (kws & _CHRISTMAS_KEYWORDS or tid in _CHRISTMAS_EXTRA) and tid not in _NOT_CHRISTMAS:
        out.append("christmas")
    return out


async def get_movie_metadata(title: str, year: int | None = None) -> dict | None:
    """Search TMDB for a movie, then fetch details for runtime + genres."""
    key = get_settings().tmdb_api_key
    if not key:
        return None

    params: dict = {"api_key": key, "query": title, "include_adult": "false"}
    if year:
        params["year"] = year

    try:
        async with httpx.AsyncClient(timeout=15) as client:
            search = await client.get(f"{TMDB_BASE}/search/movie", params=params)
            search.raise_for_status()
            results = search.json().get("results", [])
            if not results:
                return None
            best = _pick(results, title, year)

            details = await client.get(
                f"{TMDB_BASE}/movie/{best['id']}",
                params={"api_key": key, "append_to_response": "release_dates,keywords"},
            )
            details.raise_for_status()
            detail = details.json()
    except (httpx.HTTPError, KeyError, ValueError):
        return None

    release = best.get("release_date") or ""
    collection = detail.get("belongs_to_collection") or {}
    return {
        "tmdb_id": best["id"],
        # TMDB titles sometimes carry stray double spaces ("Van Halen -  Live …").
        "title": " ".join((best.get("title") or title).split()),
        "original_title": best.get("original_title"),
        "year": int(release[:4]) if release[:4].isdigit() else year,
        "overview": best.get("overview"),
        "rating": detail.get("vote_average") or best.get("vote_average"),
        "poster_path": best.get("poster_path"),
        "backdrop_path": best.get("backdrop_path"),
        "runtime": detail.get("runtime"),
        "genres": [g["name"] for g in detail.get("genres", [])],
        "match_confidence": _confidence(title, best.get("title") or ""),
        # Ranking + grouping signals (free from the details response).
        "popularity": detail.get("popularity") or best.get("popularity"),
        "vote_count": detail.get("vote_count") or best.get("vote_count"),
        "imdb_id": detail.get("imdb_id") or None,
        "collection_id": collection.get("id"),
        "certification": _certification(detail),
        "collection_name": collection.get("name"),
        "release_date": detail.get("release_date") or None,
        "universes": universes(detail),
    }


async def get_movie_metadata_by_id(tmdb_id: int) -> dict | None:
    """Fetch the ranking/grouping signals for a known TMDB id (no search step).

    Used by the ratings backfill on already-matched movies. Returns the enrichment
    fields only — title/poster/etc. are left to the original match.
    """
    key = get_settings().tmdb_api_key
    if not key or not tmdb_id:
        return None
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            r = await client.get(
                f"{TMDB_BASE}/movie/{tmdb_id}",
                params={"api_key": key, "append_to_response": "release_dates,keywords"},
            )
            r.raise_for_status()
            detail = r.json()
    except (httpx.HTTPError, ValueError):
        return None
    collection = detail.get("belongs_to_collection") or {}
    return {
        "popularity": detail.get("popularity"),
        "vote_count": detail.get("vote_count"),
        "rating": detail.get("vote_average"),
        "imdb_id": detail.get("imdb_id") or None,
        "collection_id": collection.get("id"),
        "certification": _certification(detail),
        "collection_name": collection.get("name"),
        "release_date": detail.get("release_date") or None,
        "universes": universes(detail),
    }


async def get_omdb_ratings(imdb_id: str) -> dict | None:
    """IMDB / Rotten Tomatoes / Metacritic scores for an IMDB id, via OMDb.

    Opt-in: returns None with no OMDb key. RT coverage is partial (OMDb only has
    it for some titles), so any of the three may be absent for a given film.
    """
    key = get_settings().omdb_api_key
    if not key or not imdb_id:
        return None
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            r = await client.get(
                "https://www.omdbapi.com/",
                params={"apikey": key, "i": imdb_id},
            )
            r.raise_for_status()
            data = r.json()
    except (httpx.HTTPError, ValueError):
        return None
    if data.get("Response") != "True":
        return None

    def _num(v: str | None) -> float | None:
        try:
            return float(str(v).split("/")[0])
        except (TypeError, ValueError):
            return None

    rt: int | None = None
    for src in data.get("Ratings", []):
        if src.get("Source") == "Rotten Tomatoes":
            pct = str(src.get("Value", "")).rstrip("%")
            rt = int(pct) if pct.isdigit() else None

    meta = data.get("Metascore")
    return {
        "imdb_rating": _num(data.get("imdbRating")),
        "rt_score": rt,
        "metacritic": int(meta) if str(meta).isdigit() else None,
    }


def _certification(detail: dict) -> str:
    """The movie's content rating in the configured region (PG-13, R, 12A…)
    from TMDB's release dates — theatrical first. "" = none published (kept
    distinct from NULL = not looked up yet)."""
    region = (get_settings().rating_region or "us").strip().upper()
    for country in (detail.get("release_dates") or {}).get("results", []):
        if country.get("iso_3166_1") != region:
            continue
        dates = country.get("release_dates", [])
        # TMDB types: 3 theatrical, 2 limited, 1 premiere, 4 digital, 5 physical.
        for kind in (3, 2, 1, 4, 5, 6):
            for d in dates:
                if d.get("type") == kind and (d.get("certification") or "").strip():
                    return d["certification"].strip()
    return ""


# tmdb_id -> {"url": clearlogo URL or None, "series": bool}. Cached for the
# process so the play path only hits TMDB once per movie. Transient fetch
# failures are left uncached so a later request can retry.
_logo_cache: dict[int, dict] = {}
# tmdb_id -> set of that movie's logo file paths (for collection comparison).
_logo_paths: dict[int, set[str]] = {}
# collection id -> member tmdb ids.
_collection_parts: dict[int, list[int]] = {}


async def _sibling_logo_paths(client: httpx.AsyncClient, key: str,
                              collection_id: int, tmdb_id: int) -> set[str]:
    """Every logo file used by the OTHER movies in a collection. TMDB reuses one
    file across a franchise for its series wordmark (13 of 14 Land Before Time
    movies share one), so a path found here is the series logo, not this
    movie's."""
    parts = _collection_parts.get(collection_id)
    if parts is None:
        r = await client.get(f"{TMDB_BASE}/collection/{collection_id}",
                             params={"api_key": key})
        r.raise_for_status()
        parts = [p["id"] for p in r.json().get("parts", []) if p.get("id")]
        _collection_parts[collection_id] = parts

    async def paths(mid: int) -> set[str]:
        if mid not in _logo_paths:
            r = await client.get(f"{TMDB_BASE}/movie/{mid}/images",
                                 params={"api_key": key,
                                         "include_image_language": "en,null"})
            r.raise_for_status()
            _logo_paths[mid] = {lg["file_path"] for lg in r.json().get("logos", [])
                                if lg.get("file_path")}
        return _logo_paths[mid]

    found: set[str] = set()
    for fp in await asyncio.gather(*(paths(m) for m in parts if m != tmdb_id)):
        found |= fp
    return found


async def get_movie_logo_info(tmdb_id: int) -> dict:
    """A movie's clearlogo URL plus `series`: True when the best available logo
    is the franchise's shared wordmark rather than this movie's own (the apps
    then print the subtitle — "VIII · The Big Freeze" — under it)."""
    if tmdb_id in _logo_cache:
        return _logo_cache[tmdb_id]
    key = get_settings().tmdb_api_key
    if not key:
        return {"url": None, "series": False}
    try:
        # Short timeouts: this rides the play decision, so a slow TMDB must
        # not stall playback — we just skip the logo.
        async with httpx.AsyncClient(timeout=6) as client:
            r = await client.get(
                f"{TMDB_BASE}/movie/{tmdb_id}",
                params={"api_key": key, "append_to_response": "images",
                        "include_image_language": "en,null"},
            )
            r.raise_for_status()
            data = r.json()
            logos = (data.get("images") or {}).get("logos", [])
            shared: set[str] = set()
            col = (data.get("belongs_to_collection") or {}).get("id")
            if col and logos:
                try:
                    shared = await asyncio.wait_for(
                        _sibling_logo_paths(client, key, col, tmdb_id), timeout=8)
                except (httpx.HTTPError, ValueError, asyncio.TimeoutError):
                    shared = set()  # can't tell — fall back to the plain pick
    except (httpx.HTTPError, ValueError):
        return {"url": None, "series": False}  # uncached — retry later

    info = {"url": None, "series": False}
    if logos:
        # English first (an untagged logo can be a foreign title — Land Before
        # Time VIII's was Portuguese, for a different sequel), then this movie's
        # own logo over a franchise-shared one, then PNG, then most-voted.
        def _score(lg: dict) -> tuple:
            fp = str(lg.get("file_path", ""))
            return (
                1 if lg.get("iso_639_1") == "en" else 0,
                0 if fp in shared else 1,
                1 if fp.lower().endswith(".png") else 0,
                lg.get("vote_average") or 0,
            )

        best = max(logos, key=_score)
        fp = best.get("file_path")
        if fp:
            info = {"url": f"https://image.tmdb.org/t/p/w500{fp}",
                    "series": fp in shared}
    _logo_cache[tmdb_id] = info
    return info


async def get_movie_logo(tmdb_id: int) -> str | None:
    """A movie's clearlogo (transparent PNG, ~JF-style) URL, or None."""
    return (await get_movie_logo_info(tmdb_id))["url"]


def logo_subtitle(title: str, collection_name: str | None) -> str | None:
    """What to print under a franchise-wide logo: the part of the title that
    names THIS movie. "The Land Before Time VIII: The Big Freeze" in "The Land
    Before Time Collection" -> "VIII · The Big Freeze"."""
    base = (collection_name or "").strip()
    for suffix in (" Collection", " collection", " Series", " Trilogy"):
        if base.endswith(suffix):
            base = base[: -len(suffix)].strip()
    rest = title
    if base and title.lower().startswith(base.lower()):
        rest = title[len(base):]
    rest = rest.strip(" :-–—").replace(": ", " · ")
    # "Harry Potter and the Chamber of Secrets" -> "The Chamber of Secrets"
    for joiner in ("and ", "& ", "of "):
        if rest.lower().startswith(joiner):
            rest = rest[len(joiner):]
    return (rest[:1].upper() + rest[1:]) if rest else None


# tmdb_id -> {"cast": [...], "related": [tmdb ids]}; cached per process.
_related_cache: dict[int, dict] = {}


async def get_related(tmdb_id: int) -> dict | None:
    """Top-billed cast (name, character, headshot) and TMDB's recommended +
    similar titles (as TMDB ids, best first) — one call, cached."""
    if tmdb_id in _related_cache:
        return _related_cache[tmdb_id]
    key = get_settings().tmdb_api_key
    if not key:
        return None
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            r = await client.get(
                f"{TMDB_BASE}/movie/{tmdb_id}",
                params={"api_key": key,
                        "append_to_response": "credits,recommendations,similar"},
            )
            r.raise_for_status()
            d = r.json()
    except (httpx.HTTPError, ValueError):
        return None
    img = "https://image.tmdb.org/t/p/w185"
    cast = [
        {"name": c.get("name"), "character": c.get("character") or None,
         "photo": f"{img}{c['profile_path']}" if c.get("profile_path") else None}
        for c in sorted((d.get("credits") or {}).get("cast", []),
                        key=lambda c: c.get("order", 999))[:12]
    ]
    related: list[int] = []
    for block in ("recommendations", "similar"):
        for m in (d.get(block) or {}).get("results", []):
            if m.get("id") and m["id"] not in related:
                related.append(m["id"])
    out = {"cast": cast, "related": related}
    _related_cache[tmdb_id] = out
    return out


_related_shows: dict[int, list[int]] = {}


async def get_related_shows(tmdb_id: int) -> list[int] | None:
    """The shows TMDB recommends after this one, then the similar ones (ids,
    best first), cached for the process. None when TMDB can't be reached."""
    if tmdb_id in _related_shows:
        return _related_shows[tmdb_id]
    key = get_settings().tmdb_api_key
    if not key:
        return None
    try:
        async with httpx.AsyncClient(timeout=6) as client:
            r = await client.get(f"{TMDB_BASE}/tv/{tmdb_id}",
                                 params={"api_key": key, "append_to_response": "recommendations,similar"})
            r.raise_for_status()
            d = r.json()
    except (httpx.HTTPError, ValueError):
        return None
    ids = [m["id"] for block in ("recommendations", "similar")
           for m in (d.get(block) or {}).get("results", []) if m.get("id")]
    _related_shows[tmdb_id] = list(dict.fromkeys(ids))
    return _related_shows[tmdb_id]


# collection id -> {"name", "overview", "logo", "backdrop", "poster"}.
_collection_art: dict[int, dict] = {}


async def get_collection_art(collection_id: int) -> dict | None:
    """A franchise's own art from TMDB (clearlogo, backdrop, poster, overview),
    cached for the process. None on a transient failure (retried later)."""
    if collection_id in _collection_art:
        return _collection_art[collection_id]
    key = get_settings().tmdb_api_key
    if not key:
        return None
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            r = await client.get(f"{TMDB_BASE}/collection/{collection_id}",
                                 params={"api_key": key})
            r.raise_for_status()
            d = r.json()
            # The collection endpoint ignores append_to_response — images are
            # their own request.
            ri = await client.get(
                f"{TMDB_BASE}/collection/{collection_id}/images",
                params={"api_key": key, "include_image_language": "en,null"},
            )
            logos = ri.json().get("logos", []) if ri.status_code == 200 else []
    except (httpx.HTTPError, ValueError):
        return None
    best = max(logos, key=lambda lg: (lg.get("iso_639_1") == "en",
                                      str(lg.get("file_path", "")).endswith(".png"),
                                      lg.get("vote_average") or 0), default=None)
    img = "https://image.tmdb.org/t/p/"
    art = {
        "name": d.get("name"),
        "overview": d.get("overview") or None,
        "logo": f"{img}w500{best['file_path']}" if best and best.get("file_path") else None,
        "backdrop": f"{img}original{d['backdrop_path']}" if d.get("backdrop_path") else None,
        "poster": f"{img}w500{d['poster_path']}" if d.get("poster_path") else None,
    }
    _collection_art[collection_id] = art
    return art


_company_logo: dict[int, str | None] = {}


async def get_company_logo(company_id: int | None) -> str | None:
    """A studio's logo (curated tiles use Marvel Studios / Disney Animation /
    Pixar), cached for the process. None (the Christmas tile) = no logo."""
    if company_id is None:
        return None
    if company_id in _company_logo:
        return _company_logo[company_id]
    key = get_settings().tmdb_api_key
    if not key:
        return None
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            r = await client.get(f"{TMDB_BASE}/company/{company_id}/images",
                                 params={"api_key": key})
            r.raise_for_status()
            logos = r.json().get("logos", [])
    except (httpx.HTTPError, ValueError):
        return None
    # A PNG logo reads on the dark UI; prefer the best-voted one.
    best = max(logos, key=lambda lg: (str(lg.get("file_path", "")).endswith(".png"),
                                      lg.get("vote_average") or 0), default=None)
    url = (f"https://image.tmdb.org/t/p/w500{best['file_path']}"
           if best and best.get("file_path") else None)
    _company_logo[company_id] = url
    return url


# collection id -> franchise logo URL (or None when nothing fits).
_franchise_logo: dict[int, str | None] = {}


async def get_franchise_logo(collection_id: int, name: str) -> str | None:
    """A franchise's logo. TMDB collections have no logos of their own, so:
    1. a logo shared by 2+ of its movies (the series wordmark — LOTR, Land
       Before Time), else
    2. the logo of the movie titled exactly like the franchise ("Star Wars",
       "Jurassic Park", "Rocky"), else
    3. the earliest movie whose title starts with the franchise name
       ("Harry Potter and the Sorcerer's Stone"). None → the tile shows text.
    Cached per process; a few TMDB calls per franchise the first time."""
    if collection_id in _franchise_logo:
        return _franchise_logo[collection_id]
    key = get_settings().tmdb_api_key
    if not key:
        return None
    img = "https://image.tmdb.org/t/p/w500"
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            r = await client.get(f"{TMDB_BASE}/collection/{collection_id}",
                                 params={"api_key": key})
            r.raise_for_status()
            parts = [p for p in r.json().get("parts", []) if p.get("id")]
            parts.sort(key=lambda p: p.get("release_date") or "9999")

            async def english_logos(mid: int) -> list[str]:
                rr = await client.get(f"{TMDB_BASE}/movie/{mid}/images",
                                      params={"api_key": key,
                                              "include_image_language": "en,null"})
                if rr.status_code != 200:
                    return []
                logos = rr.json().get("logos", [])
                logos.sort(key=lambda lg: (lg.get("iso_639_1") == "en",
                                           str(lg.get("file_path", "")).endswith(".png"),
                                           lg.get("vote_average") or 0), reverse=True)
                return [lg["file_path"] for lg in logos if lg.get("file_path")]

            per_movie = await asyncio.gather(*(english_logos(p["id"]) for p in parts))
    except (httpx.HTTPError, ValueError):
        return None  # uncached — retried later

    counts: dict[str, int] = {}
    for paths in per_movie:
        for fp in set(paths):
            counts[fp] = counts.get(fp, 0) + 1
    shared = max(counts.items(), key=lambda kv: kv[1], default=(None, 0))
    logo = f"{img}{shared[0]}" if shared[1] >= 2 else None

    if not logo:
        def norm(t: str) -> str:
            return " ".join("".join(ch.lower() if ch.isalnum() else " " for ch in t).split())
        target = norm(name)
        exact = [i for i, p in enumerate(parts) if norm(p.get("title", "")) == target]
        prefix = [i for i, p in enumerate(parts) if norm(p.get("title", "")).startswith(target)]
        for i in exact + prefix:  # parts are already oldest first
            if per_movie[i]:
                logo = f"{img}{per_movie[i][0]}"
                break
    _franchise_logo[collection_id] = logo
    return logo


def franchise_name(collection_name: str | None) -> str:
    """"Harry Potter Collection" -> "Harry Potter"."""
    n = (collection_name or "").strip()
    for suffix in (" Collection", " collection"):
        if n.endswith(suffix):
            n = n[: -len(suffix)].strip()
    return n


async def get_movie_videos(tmdb_id: int) -> list[dict]:
    """Official trailers/clips for a movie (YouTube-hosted) from TMDB."""
    key = get_settings().tmdb_api_key
    if not key:
        return []
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            r = await client.get(
                f"{TMDB_BASE}/movie/{tmdb_id}/videos",
                params={"api_key": key, "language": "en-US"},
            )
            r.raise_for_status()
            results = r.json().get("results", [])
    except (httpx.HTTPError, ValueError):
        return []

    videos = [
        {
            "name": v.get("name"),
            "type": v.get("type"),
            "key": v["key"],
            "url": f"https://www.youtube.com/watch?v={v['key']}",
            # Kept so trailer selection can prefer the US/official upload.
            "official": bool(v.get("official")),
            "region": v.get("iso_3166_1"),
            "size": v.get("size") or 0,
        }
        for v in results
        if v.get("site") == "YouTube" and v.get("key")
    ]
    # Trailers first, then teasers/clips/featurettes.
    order = {"Trailer": 0, "Teaser": 1, "Clip": 2, "Featurette": 3}
    videos.sort(key=lambda v: order.get(v["type"], 9))
    return videos


# --- TV shows ----------------------------------------------------------------

def _pick_show(results: list[dict], title: str, year: int | None) -> dict:
    """Like _pick for movies: exact (punctuation-blind) name, then first-air
    year, then TMDB's order — "The Office" (US, 2005) over the UK one. (An
    "earliest same-named show" tiebreak picked an obscure 1995 "The Office";
    year-numbered seasons pass a year hint instead — Tom and Jerry 1940.)"""
    want = _norm(title)

    def score(i_r: tuple[int, dict]) -> tuple:
        i, r = i_r
        names = {_norm(r.get("name", "")), _norm(r.get("original_name", ""))}
        aired = (r.get("first_air_date") or "")[:4]
        return (want in names, bool(year) and aired == str(year), -i)

    return max(enumerate(results), key=score)[1]


def _tv_certification(detail: dict) -> str:
    for r in (detail.get("content_ratings") or {}).get("results", []):
        if r.get("iso_3166_1") == "US" and r.get("rating"):
            return r["rating"]
    return ""


async def get_show_metadata(title: str, year: int | None = None,
                            country: str | None = None) -> dict | None:
    """Search TMDB TV for a show, then fetch its details. `country` ("US") is
    the Sonarr-style hint from a folder like "The Office (US)"."""
    key = get_settings().tmdb_api_key
    if not key:
        return None
    params: dict = {"api_key": key, "query": title, "include_adult": "false"}
    if year:
        params["first_air_date_year"] = year
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            r = await client.get(f"{TMDB_BASE}/search/tv", params=params)
            r.raise_for_status()
            results = r.json().get("results", [])
            if country:
                same = [x for x in results if country in (x.get("origin_country") or [])]
                results = same or results
            if not results:
                return None
            best = _pick_show(results, title, year)
            d = await client.get(f"{TMDB_BASE}/tv/{best['id']}",
                                 params={"api_key": key,
                                         "append_to_response": "content_ratings"})
            d.raise_for_status()
            detail = d.json()
    except (httpx.HTTPError, KeyError, ValueError):
        return None
    aired = detail.get("first_air_date") or best.get("first_air_date") or ""
    return {
        "tmdb_id": best["id"],
        "title": " ".join((detail.get("name") or best.get("name") or title).split()),
        "year": int(aired[:4]) if aired[:4].isdigit() else year,
        "overview": detail.get("overview") or best.get("overview"),
        "poster_path": detail.get("poster_path") or best.get("poster_path"),
        "backdrop_path": detail.get("backdrop_path") or best.get("backdrop_path"),
        "genres": [g["name"] for g in detail.get("genres", [])],
        "rating": detail.get("vote_average"),
        "certification": _tv_certification(detail),
        "status": detail.get("status"),
        "first_air_date": aired or None,
        "seasons": [s.get("season_number") for s in detail.get("seasons", [])
                    if s.get("season_number") is not None],
    }


async def get_show_metadata_by_id(tmdb_id: int) -> dict | None:
    """A show's details for a known TMDB id (manual re-match)."""
    key = get_settings().tmdb_api_key
    if not key or not tmdb_id:
        return None
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            d = await client.get(f"{TMDB_BASE}/tv/{tmdb_id}",
                                 params={"api_key": key,
                                         "append_to_response": "content_ratings"})
            d.raise_for_status()
            detail = d.json()
    except (httpx.HTTPError, ValueError):
        return None
    aired = detail.get("first_air_date") or ""
    return {
        "tmdb_id": tmdb_id,
        "title": " ".join((detail.get("name") or "").split()) or None,
        "year": int(aired[:4]) if aired[:4].isdigit() else None,
        "overview": detail.get("overview"),
        "poster_path": detail.get("poster_path"),
        "backdrop_path": detail.get("backdrop_path"),
        "genres": [g["name"] for g in detail.get("genres", [])],
        "rating": detail.get("vote_average"),
        "certification": _tv_certification(detail),
        "status": detail.get("status"),
        "first_air_date": aired or None,
        "seasons": [s.get("season_number") for s in detail.get("seasons", [])
                    if s.get("season_number") is not None],
    }


async def get_season_metadata(tmdb_id: int, season_number: int) -> dict | None:
    """A season's name/poster plus its episodes keyed by episode number."""
    key = get_settings().tmdb_api_key
    if not key or not tmdb_id:
        return None
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            r = await client.get(f"{TMDB_BASE}/tv/{tmdb_id}/season/{season_number}",
                                 params={"api_key": key})
            if r.status_code == 404:
                return None  # e.g. MythBusters' year-numbered seasons
            r.raise_for_status()
            data = r.json()
    except (httpx.HTTPError, ValueError):
        return None
    return {
        "name": data.get("name"),
        "overview": data.get("overview") or None,
        "poster_path": data.get("poster_path"),
        "air_date": data.get("air_date"),
        "episodes": {
            e["episode_number"]: {
                "title": e.get("name"),
                "overview": e.get("overview") or None,
                "still_path": e.get("still_path"),
                "air_date": e.get("air_date"),
                "runtime": e.get("runtime"),
                "rating": e.get("vote_average"),
            }
            for e in data.get("episodes", []) if e.get("episode_number") is not None
        },
    }


_show_logo_cache: dict[int, str | None] = {}


async def get_show_logo(tmdb_id: int) -> str | None:
    """A show's clearlogo URL (English first, then PNG, then most-voted)."""
    if tmdb_id in _show_logo_cache:
        return _show_logo_cache[tmdb_id]
    key = get_settings().tmdb_api_key
    if not key or not tmdb_id:
        return None
    try:
        async with httpx.AsyncClient(timeout=6) as client:
            r = await client.get(f"{TMDB_BASE}/tv/{tmdb_id}/images",
                                 params={"api_key": key, "include_image_language": "en,null"})
            r.raise_for_status()
            logos = r.json().get("logos", [])
    except (httpx.HTTPError, ValueError):
        return None  # uncached — retry later
    url = None
    if logos:
        best = max(logos, key=lambda lg: (
            1 if lg.get("iso_639_1") == "en" else 0,
            1 if str(lg.get("file_path", "")).lower().endswith(".png") else 0,
            lg.get("vote_average") or 0))
        if best.get("file_path"):
            url = f"https://image.tmdb.org/t/p/w500{best['file_path']}"
    _show_logo_cache[tmdb_id] = url
    return url
