"""Async SQLAlchemy 2.0 engine + session factory."""

from __future__ import annotations

from sqlalchemy import and_, event, exists, not_
from sqlalchemy.ext.asyncio import (
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase, Session, with_loader_criteria

from .config import get_settings


class Base(DeclarativeBase):
    """Declarative base for all ORM models."""


_settings = get_settings()

engine = create_async_engine(
    _settings.database_url,
    echo=False,
    pool_pre_ping=True,
)

SessionLocal = async_sessionmaker(engine, expire_on_commit=False, class_=AsyncSession)


async def get_session():
    """FastAPI dependency yielding an async session. These are the apps'
    sessions, so movies that only live on an offline disk are hidden here."""
    async with SessionLocal() as session:
        session.info["hide_offline"] = True
        yield session


# --- Offline disks (settings.offline_dirs) ------------------------------------
# A movie whose files are ALL on an offline disk is left out of every Movie
# query made through get_session — home rows, search, franchises, Up Next,
# Continue Watching, the movie page. The scanner's own sessions still see it,
# so a re-downloaded copy re-attaches to the same entry (progress, subtitles).
# The offline FILES themselves are hidden too: a movie with one copy on the
# offline disk and one online lists only the online copy as a version (the
# offline one used to be offered and fail with a 410 — The Night Before,
# 2026-12-14). Nothing is deleted; the rows come back when the env line goes.

_online_cond = None


def _online_files():
    """MediaFile rows NOT under an offline root (built once, lazily: models
    import this module)."""
    global _online_cond
    if _online_cond is None:
        from .models import MediaFile
        _online_cond = and_(*[not_(MediaFile.path.startswith(r))
                              for r in _settings.offline_dir_list])
    return _online_cond


@event.listens_for(Session, "do_orm_execute")
def _hide_offline_movies(state) -> None:
    if (not _settings.offline_dir_list or not state.is_select
            or not state.session.info.get("hide_offline")):
        return
    from .models import MediaFile, Movie
    cond = _online_files()
    state.statement = state.statement.options(
        with_loader_criteria(
            Movie,
            lambda cls: exists().where(MediaFile.movie_id == cls.id).where(cond),
            include_aliases=True,
            track_closure_variables=False,
        ),
        with_loader_criteria(
            MediaFile,
            lambda cls: and_(*[not_(cls.path.startswith(r))
                               for r in _settings.offline_dir_list]),
            include_aliases=True,
            track_closure_variables=False,
        ),
    )
