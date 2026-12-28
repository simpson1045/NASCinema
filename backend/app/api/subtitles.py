"""Subtitle search/download (OpenSubtitles) + WebVTT serving.

Phase 1: text subtitles for movies that lack usable ones (most of the library).
Downloaded VTTs are cached locally (not on the evictable transcode cache) since
they're tiny and worth keeping. PGS overlay is a later phase.
"""

from __future__ import annotations

import asyncio
import json
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from .. import opensubtitles as osub
from ..config import get_settings
from ..db import get_session
from ..models import Episode, MediaFile, Movie
from ..shows_scanner import tmdb_episode_numbers

router = APIRouter(prefix="/api/subtitles", tags=["subtitles"])


def _subs_dir(file_id: int) -> Path:
    d = Path(get_settings().data_dir) / "subs" / str(file_id)
    d.mkdir(parents=True, exist_ok=True)
    return d


async def _file_and_movie(file_id: int, session: AsyncSession):
    mf = await session.scalar(select(MediaFile).where(MediaFile.id == file_id))
    if not mf:
        raise HTTPException(status_code=404, detail="File not found")
    movie = None
    if mf.movie_id:
        movie = await session.scalar(select(Movie).where(Movie.id == mf.movie_id))
    return mf, movie


async def _search_terms(mf: MediaFile, movie: Movie | None, session: AsyncSession) -> dict:
    """What to ask OpenSubtitles for: the movie by title/year, or the TV
    episode by its show and numbers. Episodes used to be searched with
    nothing at all, so they always came back empty (2026-12-27)."""
    if movie:
        return {"query": movie.title, "year": movie.year}
    ep = None
    if mf.episode_id:
        ep = await session.scalar(select(Episode).where(Episode.id == mf.episode_id)
                                  .options(selectinload(Episode.show)))
    if not ep:
        return {"query": None, "year": None}
    numbers = await tmdb_episode_numbers(ep.show, ep)
    if numbers:
        return {"query": ep.show.title, "year": None, "episode": numbers}
    # No TMDB match, or a file without a number: go by the names.
    if ep.episode_number is not None and ep.season_number < 1900:
        return {"query": ep.show.title, "year": None,
                "episode": {"season": ep.season_number, "number": ep.episode_number}}
    return {"query": f"{ep.show.title} {ep.title or ''}".strip(), "year": None}


def _read_offset(file_id: int) -> float:
    try:
        return float((_subs_dir(file_id) / "offset").read_text().strip())
    except (OSError, ValueError):
        return 0.0


def _entry(file_id: int, path: Path) -> dict:
    lang = path.stem.split("-")[0]
    release = None
    meta = path.with_suffix(".json")
    if meta.exists():
        try:
            release = json.loads(meta.read_text("utf-8")).get("release") or None
        except (OSError, ValueError):
            pass
    return {
        "id": path.stem,
        "lang": lang,
        "label": lang.upper(),
        # The release it was made for ("…BluRay.720p…CHD") — what tells two
        # downloads apart in the player's subtitle menu.
        "release": release,
        "url": f"/api/subtitles/{file_id}/file/{path.name}",
    }


@router.get("/{file_id}")
async def list_subtitles(
    file_id: int, session: AsyncSession = Depends(get_session)
) -> dict:
    await _file_and_movie(file_id, session)
    subs = [_entry(file_id, p) for p in sorted(_subs_dir(file_id).glob("*.vtt"))]
    return {"file_id": file_id, "subtitles": subs, "offset": _read_offset(file_id)}


class OffsetReq(BaseModel):
    seconds: float


@router.put("/{file_id}/offset")
async def set_offset(
    file_id: int, req: OffsetReq, session: AsyncSession = Depends(get_session)
) -> dict:
    await _file_and_movie(file_id, session)
    (_subs_dir(file_id) / "offset").write_text(str(req.seconds))
    return {"offset": req.seconds}


@router.get("/{file_id}/search")
async def search_subtitles(
    file_id: int,
    lang: str = "en",
    session: AsyncSession = Depends(get_session),
) -> dict:
    mf, movie = await _file_and_movie(file_id, session)
    if not get_settings().opensubtitles_api_key:
        raise HTTPException(status_code=503, detail="OpenSubtitles not configured")
    moviehash = await asyncio.to_thread(osub.compute_moviehash, mf.path)
    terms = await _search_terms(mf, movie, session)
    results = await osub.search(languages=lang, moviehash=moviehash, **terms)
    # Found by the show's id = certainly this show, whatever the release is
    # called; found by name = check the name.
    by_id = bool((terms.get("episode") or {}).get("tmdb_id"))
    results = osub.rank(results, file_height=mf.height, file_name=Path(mf.path).name,
                        title=None if by_id else terms["query"])
    return {"results": results, "moviehash_matched": bool(moviehash)}


class DownloadReq(BaseModel):
    os_file_id: int
    language: str = "und"
    release: str | None = None  # from the search result; shown in the menu


@router.post("/{file_id}/download")
async def download_subtitle(
    file_id: int, req: DownloadReq, session: AsyncSession = Depends(get_session)
) -> dict:
    await _file_and_movie(file_id, session)
    raw = await osub.download_srt(req.os_file_id)
    if not raw:
        raise HTTPException(status_code=502, detail="Subtitle download failed")
    name = f"{req.language}-{req.os_file_id}.vtt"
    path = _subs_dir(file_id) / name
    await asyncio.to_thread(path.write_text, osub.srt_to_vtt(raw), "utf-8")
    if req.release:
        await asyncio.to_thread(path.with_suffix(".json").write_text,
                                json.dumps({"release": req.release}), "utf-8")
    return _entry(file_id, path)


@router.get("/{file_id}/file/{name}")
async def serve_subtitle(file_id: int, name: str):
    if not name.endswith(".vtt") or "/" in name or "\\" in name or ".." in name:
        raise HTTPException(status_code=400, detail="Bad name")
    path = _subs_dir(file_id) / name
    if not path.exists():
        raise HTTPException(status_code=404, detail="Subtitle not found")
    data = await asyncio.to_thread(path.read_bytes)
    return Response(content=data, media_type="text/vtt")
