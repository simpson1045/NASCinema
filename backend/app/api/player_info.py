"""The player's own screen: what's playing, who's in it, facts about it."""

from __future__ import annotations

import asyncio

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from .. import player_info as info
from ..db import get_session
from ..metadata import get_show_logo
from ..models import Episode, MediaFile, Movie, Show
from ..shows_scanner import tmdb_episode_numbers
from .movies import _logo_fields

router = APIRouter(prefix="/api/player-info", tags=["player"])

_MOST_PEOPLE = 24  # the panel's list; a big film credits a hundred


async def _playing(file_id: int, session: AsyncSession) -> tuple[Movie | None, Episode | None]:
    mf = await session.scalar(select(MediaFile).where(MediaFile.id == file_id))
    if not mf:
        raise HTTPException(status_code=404, detail="File not found")
    if mf.movie_id:
        return await session.scalar(select(Movie).where(Movie.id == mf.movie_id)), None
    if mf.episode_id:
        return None, await session.scalar(select(Episode).where(Episode.id == mf.episode_id)
                                          .options(selectinload(Episode.show)))
    return None, None


async def _cast_and_facts(movie: Movie | None, ep: Episode | None) -> dict:
    out: dict = {"cast": [], "facts": []}
    key = None
    if movie and movie.tmdb_id:
        key = info.trivia_key(movie.tmdb_id)
        out = await info.movie_info(movie.tmdb_id)
    elif ep and (numbers := await tmdb_episode_numbers(ep.show, ep)):
        key = info.trivia_key(episode=numbers)
        out = await info.episode_info(
            numbers, ep.season_number,
            # The file's second half only counts when the numbers are the folder's own.
            ep.episode_end if numbers["number"] == ep.episode_number else None)
    out = await asyncio.to_thread(info.with_trivia, key, out)
    return {**out, "cast": out["cast"][:_MOST_PEOPLE]}


@router.get("/{file_id}")
async def player_info(file_id: int, session: AsyncSession = Depends(get_session)) -> dict:
    """Everything the main screen shows. Works without TMDB, just barer."""
    movie, ep = await _playing(file_id, session)
    out = {"file_id": file_id, "kind": None, "title": None, "line": "", "logo": None,
           "logo_subtitle": None, "show": None, "overview": None, "details": []}
    if movie:
        hours, mins = divmod(movie.runtime or 0, 60)
        out |= {
            "kind": "movie", "title": movie.title, "line": str(movie.year or ""),
            **await _logo_fields(movie), "overview": movie.overview,
            "details": [str(movie.year or ""), movie.certification or "",
                        f"{hours}h {mins}m" if hours else (f"{mins} min" if mins else ""),
                        ", ".join((movie.genres or [])[:3])],
        }
    elif ep:
        line = "Special" if ep.season_number == 0 else f"Season {ep.season_number}"
        if ep.episode_number is not None:
            line += f" · Episode {ep.episode_number}"
        out |= {
            "kind": "episode", "title": ep.title or line, "line": line,
            "show": ep.show.title,
            "logo": await get_show_logo(ep.show.tmdb_id) if ep.show.tmdb_id else None,
            "overview": ep.overview or ep.show.overview,
            "details": [ep.show.certification or "", f"{ep.runtime} min" if ep.runtime else "",
                        ", ".join((ep.show.genres or [])[:3])],
        }
    out["details"] = [d for d in out["details"] if d]
    return {**out, **await _cast_and_facts(movie, ep),
            "on_screen": await asyncio.to_thread(info.on_screen, file_id)}


@router.get("/{file_id}/photos")
async def scan_photos(file_id: int, session: AsyncSession = Depends(get_session)) -> dict:
    """For tools/onscreen/scan.py: whose faces to look for in this file."""
    movie, ep = await _playing(file_id, session)
    return {"people": await info.photos((await _cast_and_facts(movie, ep))["cast"])}


class Stretches(BaseModel):
    seen: list[tuple[float, float]]
    near: list[tuple[float, float]] = []


class OnScreen(BaseModel):
    people: dict[int, Stretches]


@router.put("/{file_id}/on-screen")
async def set_on_screen(file_id: int, body: OnScreen, session: AsyncSession = Depends(get_session)) -> dict:
    """The scan's result. Scanning again replaces it."""
    await _playing(file_id, session)
    people = {str(k): v.model_dump() for k, v in body.people.items()}
    await asyncio.to_thread(info.save_on_screen, file_id, people)
    return {"people": len(people)}


class Fact(BaseModel):
    label: str = Field(min_length=1, max_length=40)
    text: str = Field(min_length=1, max_length=300)
    source: str = Field(min_length=1)  # where it says so; kept, not shown


class Trivia(BaseModel):
    facts: list[Fact]
    first: list[int] = []  # TMDB people to show ahead of the rest
    names: dict[int, str] = {}  # TMDB person -> the name they go by


@router.put("/{file_id}/trivia")
async def set_trivia(file_id: int, body: Trivia, session: AsyncSession = Depends(get_session)) -> dict:
    """Trivia for what this file is (all its versions). Again = replace it."""
    movie, ep = await _playing(file_id, session)
    numbers = await tmdb_episode_numbers(ep.show, ep) if ep else None
    key = info.trivia_key(movie.tmdb_id if movie else None, numbers)
    if not key:
        raise HTTPException(status_code=409, detail="Not matched to TMDB")
    await asyncio.to_thread(info.save_trivia, key, [f.model_dump() for f in body.facts], body.first, body.names)
    return {"key": key, "facts": len(body.facts)}


@router.get("/{file_id}/people")
async def player_people(file_id: int, session: AsyncSession = Depends(get_session)) -> dict:
    """The panel: what else each of them is in, and which of it is here."""
    movie, ep = await _playing(file_id, session)
    cast = (await _cast_and_facts(movie, ep))["cast"]
    shelf: dict[tuple[str, int], str] = {
        ("movie", t): title for t, title in (await session.execute(
            select(Movie.tmdb_id, Movie.title).where(Movie.tmdb_id.is_not(None)))).all()}
    skip = {("movie", movie.tmdb_id)} if movie and movie.tmdb_id else set()
    for sid, tmdb_id, title, season_map in (await session.execute(
            select(Show.id, Show.tmdb_id, Show.title, Show.season_map))).all():
        ids = {("tv", t) for t in [tmdb_id, *(m[1] for m in season_map or [])] if t}
        if ep and sid == ep.show_id:
            skip |= ids  # a merged show is still this show
        shelf |= {i: title for i in ids}
    who = await info.people([p["id"] for p in cast if p["id"]], skip, shelf)
    return {"people": {str(k): v for k, v in who.items()}, "facts": info.shelf_facts(cast, who)}
