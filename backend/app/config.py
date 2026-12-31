"""Application settings — everything is configuration, nothing hardcoded."""

from __future__ import annotations

import os
from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="NASCINEMA_",
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # Server
    host: str = "0.0.0.0"
    port: int = 8400
    public_url: str = ""
    cors_origins: str = "*"
    # Where the people watching are: holidays on the home screen go by it (the
    # server itself usually runs on UTC).
    timezone: str = "America/Los_Angeles"

    # Security
    secret_key: str = "change-me-to-a-long-random-string"
    # Nothing in the API answers without signing in (app/guard.py). Off = open
    # to anyone who can reach the server; only for moving older apps over.
    require_login: bool = True

    # Database (async psycopg3 driver)
    database_url: str = (
        "postgresql+psycopg://nascinema:nascinema@localhost:5432/nascinema"
    )

    # Media
    media_dirs: str = ""
    # Library folders whose disk is dead/offline (the scratch SSD pool,
    # 2026-12-13): never scanned or pruned (entries, progress and subs stay),
    # never opened (a read would hang), and their movies are hidden from the
    # apps unless they also have a file somewhere else. Same separator as
    # media_dirs. Empty it again when the disk is back.
    offline_dirs: str = ""
    # TV show roots (Sonarr layout: <Show>/Season N/<Show> - SxxEyy - Title.ext).
    show_dirs: str = ""
    data_dir: Path = Path(".nascinema")
    # Persistent HLS transcode cache cap (GiB); LRU eviction. 0 = unlimited.
    transcode_cache_gb: float = 20.0
    # Video transcode backend: auto (GPU if a working NVENC is found, else CPU),
    # nvenc (force GPU), or cpu (force x264).
    transcode_hwaccel: str = "auto"
    # Where transcoded HLS segments live. Blank = <data_dir>/hls (local to the
    # app host). Point at a NAS share (UNC) to keep the cache off the host.
    cache_dir: str = ""

    # Integrations
    tmdb_api_key: str = ""
    opensubtitles_api_key: str = ""
    # OMDb (omdbapi.com) — optional; enables IMDB/Rotten Tomatoes/Metacritic
    # scores. Free key, 1k/day. Blank = those scores stay null.
    omdb_api_key: str = ""

    # FFmpeg overrides (auto-discovered when blank)
    ffmpeg: str = ""
    ffprobe: str = ""
    # yt-dlp for caching movie trailers (reused from NASRadio's setup).
    # Auto-discovered (PATH / C:\ytdl / common dirs) when blank.
    yt_dlp: str = ""
    # Where cached trailer MP4s live. Blank = <data_dir>/trailers.
    trailers_dir: str = ""
    # Max trailer resolution to cache. 2160 = grab 4K when it exists, else the
    # ladder falls to 1440p, then 1080p. VP9 (not AV1) so the Roku Ultra decodes
    # it; cached as MKV. Lower this if storage/bandwidth is a concern.
    trailer_max_height: int = 2160
    # Apple TV is the first trailer source (the distributor's own cut: real
    # theatrical trailers, 7–25 Mbps, 5.1/Atmos, HDR when offered); YouTube is
    # the fallback. Region picks Apple's storefront (two-letter country code)
    # and locale its language — trailers and availability differ by country.
    apple_trailers: bool = True
    trailer_region: str = "us"
    trailer_locale: str = "en-US"
    # Whose content ratings to show (two-letter country: us → PG-13/R, gb →
    # 12A/15, de → FSK …).
    rating_region: str = "us"
    # Native (Windows) renderers read direct-play files straight off the NAS
    # share instead of the HTTP stream. The backend sees them at container
    # paths, so map prefixes to the share, ';'-separated, e.g.
    #   /movies=\\192.168.0.248\Totally Legal Movies
    # Blank = never send a path (clients stream). The app checks the path is
    # reachable before using it, and streams if not.
    native_path_map: str = ""
    # Track Manager strip worker: SSD staging dir (write the stripped copy
    # here, verify, then move it onto the HDD pool — reading and writing the
    # same HDD pool at once thrashes it), and the 1-minute load average above
    # which it waits before starting a job (the HDDs are busy — e.g. another
    # strip or a scan).
    strip_dir: str = "/scratch"
    strip_max_load: float = 8.0

    # Wired renderer (the theater PC). MAC enables POST /api/renderer/wake —
    # the phone wakes the sleeping renderer before "Play on <renderer>".
    # Blank = no wired renderer in this deployment. Get the MAC via `getmac`.
    renderer_mac: str = ""
    wol_broadcast: str = "255.255.255.255"
    # Remote control (/api/remote — Claude via ADMS, any automation): a shared
    # secret, sent as Bearer or X-Remote-Token. Blank = remote control off.
    remote_token: str = ""

    # Extras DB (crowdsourced bonus-feature naming — see EXTRAS_DB.md).
    # Opt-in: fingerprint extras so they can later be matched/contributed.
    contribute_extras: bool = False
    fpcalc: str = ""  # Chromaprint binary; auto-discovered when blank

    @property
    def show_dir_list(self) -> list[str]:
        """TV show folders, split like media_dirs."""
        if not self.show_dirs.strip():
            return []
        return [p.strip() for p in self.show_dirs.split(os.pathsep) if p.strip()]

    @property
    def media_dir_list(self) -> list[str]:
        """Library folders to scan, split on the OS path separator (';' on
        Windows) — minus any that are offline."""
        if not self.media_dirs.strip():
            return []
        dirs = [p.strip() for p in self.media_dirs.split(os.pathsep) if p.strip()]
        return [d for d in dirs if not self.is_offline(d)]

    @property
    def offline_dir_list(self) -> list[str]:
        """Offline library roots, normalized, each ending in a separator (so
        /movies-ssd never matches /movies-ssd2)."""
        return [os.path.join(os.path.normpath(p.strip()), "")
                for p in self.offline_dirs.split(os.pathsep) if p.strip()]

    def is_offline(self, path: str) -> bool:
        """Is this file/folder on an offline disk? Pure string check — never
        touches the (possibly hung) filesystem."""
        p = os.path.join(os.path.normpath(path), "")
        return any(p.startswith(r) for r in self.offline_dir_list)

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
