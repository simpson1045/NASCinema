"""Offline library roots (dead scratch SSD pool, 2026-12-13)."""
import os

from app.config import Settings

SEP = os.pathsep


def _s(**kw):
    return Settings(_env_file=None, **kw)


def test_offline_root_matches_its_files_only():
    s = _s(offline_dirs="/movies-ssd")
    assert s.is_offline("/movies-ssd/Rambo III (1988)/Rambo III (1988).mkv")
    assert s.is_offline("/movies-ssd")
    assert not s.is_offline("/movies/Elf (2003)/Elf (2003).mkv")
    assert not s.is_offline("/movies-ssd2/x.mkv")  # no prefix false-positive


def test_offline_roots_are_not_scanned():
    s = _s(media_dirs=f"/movies{SEP}/movies-ssd", offline_dirs="/movies-ssd/")
    assert s.media_dir_list == ["/movies"]


def test_nothing_offline_by_default():
    s = _s(media_dirs=f"/movies{SEP}/movies-ssd")
    assert s.media_dir_list == ["/movies", "/movies-ssd"]
    assert not s.is_offline("/movies-ssd/a.mkv")
