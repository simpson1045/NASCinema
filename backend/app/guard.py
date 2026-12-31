"""The gate in front of the API: no sign-in, no answer.

One place decides, for every request, so a new endpoint is locked from the day
it's written. Everything under /api (plus the API docs) needs a session token,
except what's listed here. Plain ASGI, so movie streams pass straight through.
"""

from __future__ import annotations

import hmac
import re
from urllib.parse import parse_qs

from starlette.responses import JSONResponse

from . import auth
from .config import get_settings

# Open to everyone. The updater stays open so an app that can't sign in (too
# old, or broken) can still be replaced by a newer one; the builds are public.
OPEN = {
    ("GET", "/api/health"),
    ("GET", "/api/setup/status"),
    ("POST", "/api/setup/admin"),
    ("POST", "/api/auth/login"),
    ("POST", "/api/auth/redeem-invite"),
    ("GET", "/api/update/check"),
    # The TV's cast page reports its errors here (kept in memory, 200 lines).
    ("POST", "/cast/log"),
}
OPEN_PREFIXES = ("/api/update/download/",)

# What a media token may fetch: the files a player or a TV loads by itself.
MEDIA = re.compile(
    r"/api/(stream/\d+/(direct|master\.m3u8|seg_\d+\.ts)"
    r"|movies/\d+/trailer"
    r"|subtitles/\d+/file/[^/]+)")

# Changes to the library or the server itself: admins only.
ADMIN = re.compile(
    r"/api/(users(/.*)?|scan|reprobe|rematch-unmatched|backfill-[a-z]+|trailers/.*"
    r"|track-manager/.*|movies/\d+|extras/\d+|shows/\d+/.*|player-info/\d+/.*)")


def _needs_login(path: str) -> bool:
    return (path == "/api" or path.startswith("/api/")
            or path.startswith(("/docs", "/redoc", "/openapi.json", "/cast/log")))


def _needs_admin(method: str, path: str) -> bool:
    # (POST /cast/log is open, see above; reading or clearing it isn't.)
    if path.startswith(("/api/users", "/docs", "/redoc", "/openapi.json", "/cast/log")):
        return True
    return method not in ("GET", "HEAD") and bool(ADMIN.fullmatch(path))


def _remote_token_ok(headers: dict[bytes, bytes]) -> bool:
    want = get_settings().remote_token.strip()
    given = headers.get(b"x-remote-token", b"").decode("latin-1").strip() or \
        headers.get(b"authorization", b"").decode("latin-1").removeprefix("Bearer ").strip()
    return bool(want) and hmac.compare_digest(given.encode(), want.encode())


class LoginGuard:
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] == "websocket":  # the API has none; Socket.IO sits outside
            if get_settings().require_login:
                await send({"type": "websocket.close", "code": 1008})
                return
            await self.app(scope, receive, send)
            return
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return
        refusal = await self._check(scope)
        await (refusal or self.app)(scope, receive, send)

    async def _check(self, scope) -> JSONResponse | None:
        method, path = scope["method"], scope["path"]
        as_get = "GET" if method == "HEAD" else method
        if (method == "OPTIONS" or not _needs_login(path)
                or (as_get, path) in OPEN
                or (as_get == "GET" and path.startswith(OPEN_PREFIXES))):
            return None
        headers = dict(scope["headers"])
        # The remote control has its own key, checked by its own router. The
        # same key may wake the theater PC, which is how a movie night starts.
        if path.startswith("/api/remote/"):
            return None
        if (method, path) == ("POST", "/api/renderer/wake") and _remote_token_ok(headers):
            return None

        # Who is it? Worked out even while login isn't required yet, so the
        # sign-in screens work before the switch is flipped.
        header = headers.get(b"authorization", b"").decode("latin-1")
        user = kind = None
        if header.startswith("Bearer "):
            user, kind = await auth.resolve(header[7:].strip())
        elif b"token=" in scope["query_string"]:
            given = parse_qs(scope["query_string"].decode("latin-1")).get("token", [""])[0]
            user, kind = await auth.resolve(given)
            if kind != "media":  # a session token doesn't belong in a URL (logs)
                user = kind = None
        if user and kind == "media" and not (as_get == "GET" and MEDIA.fullmatch(path)):
            user = kind = None
        if user:
            scope.setdefault("state", {})["user"] = user

        always = path.startswith(("/api/auth/", "/api/users"))
        if not get_settings().require_login and not always:
            return None
        if user is None:
            return JSONResponse({"detail": "Sign in first"}, 401,
                                headers={"WWW-Authenticate": "Bearer"})
        if _needs_admin(method, path) and user["role"] != "admin":
            return JSONResponse({"detail": "Admins only"}, 403)
        return None


async def socket_allowed(sent: object) -> bool:
    """Socket.IO sign-in: the app sends {"token": <session token>}."""
    if not get_settings().require_login:
        return True
    token = sent.get("token") if isinstance(sent, dict) else None
    user, kind = await auth.resolve(token) if isinstance(token, str) and token else (None, None)
    return user is not None and kind == "session"
