"""Offline disk: hide offline COPIES too, not just all-offline movies.

The Night Before (2015) had one copy on the dead SSD (/movies-ssd) and one on
the HDD (/movies). The movie page and the remote listed both; the app picked
the SSD one and got a 410 (2026-12-14). Runs the real ORM hook on an
in-memory SQLite database.
"""
from types import SimpleNamespace

import pytest
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session, selectinload

import app.db as db
from app.db import Base
from app.models import MediaFile, Movie


@pytest.fixture()
def session(monkeypatch):
    # Pin the offline roots (POSIX, like the container) — config's normpath
    # would give backslashes on a Windows test box.
    monkeypatch.setattr(db, "_settings",
                        SimpleNamespace(offline_dir_list=["/movies-ssd/"]))
    monkeypatch.setattr(db, "_online_cond", None)
    eng = create_engine("sqlite://")
    Base.metadata.create_all(eng, tables=[Movie.__table__, MediaFile.__table__])
    with Session(eng) as s:
        both = Movie(id=1, title="The Night Before", year=2015)
        ssd_only = Movie(id=2, title="Rambo III", year=1988)
        hdd_only = Movie(id=3, title="Elf", year=2003)
        s.add_all([both, ssd_only, hdd_only])
        s.add_all([
            MediaFile(id=1416, movie_id=1, path="/movies-ssd/The Night Before (2015)/a.mp4"),
            MediaFile(id=9101, movie_id=1, path="/movies/The Night Before (2015)/a.mp4"),
            MediaFile(id=20, movie_id=2, path="/movies-ssd/Rambo III (1988)/r.mkv"),
            MediaFile(id=30, movie_id=3, path="/movies/Elf (2003)/e.mkv"),
            MediaFile(id=31, movie_id=3, path="/movies-ssd2/Elf (2003)/e2.mkv"),  # not a prefix match
        ])
        s.commit()
        s.info["hide_offline"] = True
        yield s


def test_movie_with_a_copy_on_each_disk_lists_only_the_online_copy(session):
    m = session.scalars(select(Movie).where(Movie.id == 1)
                        .options(selectinload(Movie.files))).one()
    assert [f.id for f in m.files] == [9101]


def test_offline_copy_is_hidden_by_id_too(session):
    assert session.get(MediaFile, 1416) is None
    assert session.get(MediaFile, 9101) is not None


def test_all_offline_movie_still_hidden(session):
    ids = session.scalars(select(Movie.id).order_by(Movie.id)).all()
    assert ids == [1, 3]


def test_similar_prefix_is_not_offline(session):
    m = session.scalars(select(Movie).where(Movie.id == 3)
                        .options(selectinload(Movie.files))).one()
    assert sorted(f.id for f in m.files) == [30, 31]


def test_scanner_sessions_still_see_everything(session):
    session.info["hide_offline"] = False
    session.expire_all()
    assert session.get(MediaFile, 1416, populate_existing=True) is not None
    assert len(session.scalars(select(Movie)).all()) == 3
