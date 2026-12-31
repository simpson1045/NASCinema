"""Accounts and sign-in (same rules as NASRadio's app/auth.py).

Passwords are scrypt hashes. A sign-in gives a signed session token (30 days,
sent as "Authorization: Bearer"), which the app trades for a fresh one while
it's in use, so only a device left alone for 30 days signs in again. Players,
image loaders and Chromecast can't send a header, so media URLs carry a
separate media token (7 days, `?token=`) that can only fetch media.

Both tokens hold the user's `token_version`: raising it (new password, "sign
out everywhere") kills every token that user has.

The gate itself is app/guard.py. The endpoints are app/api/auth.py.
"""

from __future__ import annotations

import asyncio
import base64
import hashlib
import hmac
import os
import secrets
import time
from datetime import datetime, timedelta, timezone

from itsdangerous import BadData, URLSafeTimedSerializer
from sqlalchemy import delete, func, select, text, update

from .config import get_settings

SESSION_MAX_AGE = 30 * 24 * 60 * 60
MEDIA_MAX_AGE = 7 * 24 * 60 * 60
MIN_PASSWORD = 8
ROLES = ("admin", "user")

# scrypt cost parameters (RFC 7914).
_N = 2**14
_R = 8
_P = 1
_DKLEN = 32


class AuthError(Exception):
    """A refusal to show the person, with its HTTP status."""

    def __init__(self, message: str, status: int = 400):
        super().__init__(message)
        self.message = message
        self.status = status


# --- passwords ----------------------------------------------------------------

def hash_password(password: str) -> str:
    salt = os.urandom(16)
    dk = hashlib.scrypt(password.encode(), salt=salt, n=_N, r=_R, p=_P, dklen=_DKLEN)
    return "scrypt${}${}".format(
        base64.b64encode(salt).decode(), base64.b64encode(dk).decode()
    )


def verify_password(password: str, stored: str) -> bool:
    try:
        scheme, salt_b64, dk_b64 = stored.split("$")
        if scheme != "scrypt":
            return False
        salt = base64.b64decode(salt_b64)
        expected = base64.b64decode(dk_b64)
    except (ValueError, TypeError):
        return False
    actual = hashlib.scrypt(
        password.encode(), salt=salt, n=_N, r=_R, p=_P, dklen=len(expected)
    )
    return hmac.compare_digest(actual, expected)


# scrypt is slow on purpose: off the event loop, and two at a time, so a flood
# of sign-ins can't take the CPU away from a movie.
_hashing = asyncio.Semaphore(2)
_NOBODY = hash_password(secrets.token_hex(16))


async def _hash(password: str) -> str:
    async with _hashing:
        return await asyncio.to_thread(hash_password, password)


async def _verify(password: str, stored: str) -> bool:
    async with _hashing:
        return await asyncio.to_thread(verify_password, password, stored)


# --- tokens -------------------------------------------------------------------

def _serializer(salt: str) -> URLSafeTimedSerializer:
    return URLSafeTimedSerializer(get_settings().secret_key, salt=salt)


def create_session_token(user_id: int, token_version: int) -> str:
    return _serializer("session").dumps({"uid": user_id, "tv": token_version})


def create_media_token(user_id: int, token_version: int) -> str:
    return _serializer("media").dumps({"uid": user_id, "tv": token_version})


def _load(token: str, salt: str, max_age: int) -> dict | None:
    try:
        payload = _serializer(salt).loads(token, max_age=max_age)
    except BadData:
        return None
    return payload if isinstance(payload, dict) and "uid" in payload else None


# --- user lookups ---------------------------------------------------------------
# Every request asks who this is, so the answer is kept for a few seconds. All
# changes go through this module (one process) and drop it at once;
# manage_users.py is another process, so its changes take up to _KEEP_S.

_KEEP_S = 15.0
_users: dict[int, tuple[float, dict]] = {}


def _dict(u) -> dict:
    return {"id": u.id, "username": u.username, "role": u.role,
            "token_version": u.token_version}


def public_user(user: dict) -> dict:
    return {k: user[k] for k in ("id", "username", "role")}


def _sessions():
    from .db import SessionLocal
    return SessionLocal()


async def get_user(user_id: int) -> dict | None:
    from .models import User
    kept = _users.get(user_id)
    if kept and time.monotonic() - kept[0] < _KEEP_S:
        return kept[1]
    async with _sessions() as s:
        u = await s.get(User, user_id)
    if u is None:
        _users.pop(user_id, None)
        return None
    _users[user_id] = (time.monotonic(), _dict(u))
    return _users[user_id][1]


async def resolve(token: str) -> tuple[dict | None, str | None]:
    """(user, "session" | "media"), or (None, None) for a token that's bad,
    expired or revoked."""
    scope, payload = "session", _load(token, "session", SESSION_MAX_AGE)
    if payload is None:
        scope, payload = "media", _load(token, "media", MEDIA_MAX_AGE)
    if payload is None:
        return None, None
    user = await get_user(payload["uid"])
    if user is None or payload.get("tv") != user["token_version"]:
        return None, None
    return user, scope


# --- wrong passwords / wrong invite codes ---------------------------------------
# Per address: five free misses, then a wait that doubles from 30 s up to 15 min.
# Not per username, or a stranger could keep the owner locked out.

FREE_MISSES = 5
MAX_WAIT_S = 900
_FORGET_S = 3600
_misses: dict[str, tuple[int, float]] = {}  # address -> (count, time of the last)


def wait_left(address: str) -> int:
    n, last = _misses.get(address, (0, 0.0))
    if n < FREE_MISSES:
        return 0
    wait = min(MAX_WAIT_S, 30 * 2 ** min(n - FREE_MISSES, 10))
    return max(0, int(last + wait - time.monotonic() + 0.999))


def missed(address: str) -> None:
    now = time.monotonic()
    for a in [a for a, (_, t) in _misses.items() if now - t > _FORGET_S]:
        del _misses[a]
    _misses[address] = (_misses.get(address, (0, 0.0))[0] + 1, now)


def cleared(address: str) -> None:
    _misses.pop(address, None)


# --- accounts ---------------------------------------------------------------------

def _check_new(username: str | None, password: str | None) -> str:
    name = (username or "").strip()
    if not name:
        raise AuthError("Username required")
    if len(name) > 64:
        raise AuthError("That username is too long")
    _check_password(password)
    return name


def _check_password(password: str | None) -> None:
    if len(password or "") < MIN_PASSWORD:
        raise AuthError(f"Password must be at least {MIN_PASSWORD} characters")


def _check_role(role: str) -> None:
    if role not in ROLES:
        raise AuthError("Role must be admin or user")


async def _by_name(s, username: str):
    from .models import User
    return await s.scalar(
        select(User).where(func.lower(User.username) == username.strip().lower()))


async def authenticate(username: str, password: str) -> dict | None:
    async with _sessions() as s:
        u = await _by_name(s, username)
    # An unknown name takes as long as a wrong password, so names can't be guessed.
    ok = await _verify(password, u.password_hash if u else _NOBODY)
    return _dict(u) if u and ok else None


async def user_count() -> int:
    from .models import User
    async with _sessions() as s:
        return await s.scalar(select(func.count()).select_from(User)) or 0


async def list_users() -> list[dict]:
    from .models import User
    async with _sessions() as s:
        rows = (await s.scalars(select(User).order_by(User.id))).all()
    return [{**public_user(_dict(u)), "created_at": u.created_at.isoformat()} for u in rows]


async def _lock_users(s) -> None:
    """Two requests at once must not both pass a check on the users table."""
    if s.bind.dialect.name == "postgresql":
        await s.execute(text("LOCK TABLE users IN EXCLUSIVE MODE"))


async def create_user(username: str | None, password: str | None, role: str = "user",
                      *, first: bool = False) -> dict:
    """`first` = the very first account: only while there are none."""
    from .models import User
    name = _check_new(username, password)
    _check_role(role)
    hashed = await _hash(password)
    async with _sessions() as s:
        await _lock_users(s)
        if first and await s.scalar(select(func.count()).select_from(User)):
            raise AuthError("Setup already completed", 409)
        if await _by_name(s, name):
            raise AuthError(f"The username '{name}' is taken")
        u = User(username=name, password_hash=hashed, role=role)
        s.add(u)
        await s.commit()
        return _dict(u)


async def _change(user_id: int, **values) -> dict:
    """Update a user and forget the kept copy. 404 if there's no such user."""
    from .models import User
    async with _sessions() as s:
        u = await s.get(User, user_id)
        if u is None:
            raise AuthError("User not found", 404)
        if values.pop("revoke", False):
            u.token_version += 1
        for k, v in values.items():
            setattr(u, k, v)
        await s.commit()
        _users.pop(user_id, None)
        return _dict(u)


async def set_password(user_id: int, password: str | None) -> dict:
    _check_password(password)
    return await _change(user_id, password_hash=await _hash(password), revoke=True)


async def change_own_password(user_id: int, current: str, new: str | None) -> dict:
    from .models import User
    _check_password(new)
    async with _sessions() as s:
        u = await s.get(User, user_id)
    if u is None or not await _verify(current, u.password_hash):
        raise AuthError("Current password is incorrect", 403)
    return await set_password(user_id, new)


async def revoke(user_id: int) -> dict:
    return await _change(user_id, revoke=True)


async def _last_admin(s, user) -> bool:
    from .models import User
    if user.role != "admin":
        return False
    return (await s.scalar(select(func.count()).select_from(User)
                           .where(User.role == "admin")) or 0) <= 1


async def set_role(user_id: int, role: str) -> dict:
    from .models import User
    _check_role(role)
    async with _sessions() as s:
        await _lock_users(s)
        u = await s.get(User, user_id)
        if u is None:
            raise AuthError("User not found", 404)
        if role == "user" and await _last_admin(s, u):
            raise AuthError("Can't demote the only admin")
        u.role = role
        await s.commit()
        _users.pop(user_id, None)
        return _dict(u)


async def delete_user(user_id: int) -> None:
    from .models import Invite, User
    async with _sessions() as s:
        await _lock_users(s)
        u = await s.get(User, user_id)
        if u is None:
            raise AuthError("User not found", 404)
        if await _last_admin(s, u):
            raise AuthError("Can't delete the only admin")
        # Their unused codes go too: an admin who was removed can't come back in.
        await s.execute(delete(Invite).where(Invite.created_by == user_id,
                                             Invite.used_at.is_(None)))
        await s.delete(u)
        await s.commit()
        _users.pop(user_id, None)


# --- invite codes -------------------------------------------------------------------
# No open sign-up: an admin makes a one-time code, the new person picks their
# own username and password with it.

INVITE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # no 0/O, 1/I/L
INVITE_HOURS = 24


def normalize_code(code: str | None) -> str:
    return "".join(ch for ch in (code or "").upper() if ch.isalnum())


def format_code(code: str) -> str:
    return f"{code[:4]}-{code[4:]}"


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _invite_dict(i) -> dict:
    return {"code": format_code(i.code), "role": i.role,
            "expires_at": i.expires_at.isoformat()}


async def create_invite(created_by: int, role: str = "user", hours: int = INVITE_HOURS) -> dict:
    from .models import Invite
    _check_role(role)
    code = "".join(secrets.choice(INVITE_ALPHABET) for _ in range(8))
    async with _sessions() as s:
        i = Invite(code=code, role=role, created_by=created_by,
                   expires_at=_now() + timedelta(hours=max(1, min(int(hours), 24 * 7))))
        s.add(i)
        await s.commit()
        return _invite_dict(i)


async def list_invites() -> list[dict]:
    """Codes that can still be used."""
    from .models import Invite
    async with _sessions() as s:
        rows = (await s.scalars(
            select(Invite).where(Invite.used_at.is_(None), Invite.expires_at > _now())
            .order_by(Invite.created_at.desc()))).all()
    return [_invite_dict(i) for i in rows]


async def delete_invite(code: str) -> bool:
    from .models import Invite
    async with _sessions() as s:
        r = await s.execute(delete(Invite).where(Invite.code == normalize_code(code),
                                                 Invite.used_at.is_(None)))
        await s.commit()
        return r.rowcount > 0


class BadCode(AuthError):
    """A wrong invite code (these count as misses; a taken name doesn't)."""


async def redeem_invite(code: str | None, username: str | None, password: str | None) -> dict:
    """Make an account from a code. The code is claimed first, so two people
    can't use it at once, and let go again if the account can't be made."""
    from .models import Invite
    clean = normalize_code(code)
    _check_new(username, password)
    async with _sessions() as s:
        role = await s.scalar(
            update(Invite).where(Invite.code == clean, Invite.used_at.is_(None),
                                 Invite.expires_at > _now())
            .values(used_at=_now()).returning(Invite.role)
            .execution_options(synchronize_session=False))
        await s.commit()
    if role is None:
        raise BadCode("That invite code isn't valid or has expired. Ask for a new one.")
    values: dict = {"used_at": None}
    try:
        user = await create_user(username, password, role)
        values = {"used_by": user["id"]}
        return user
    finally:
        async with _sessions() as s:
            await s.execute(update(Invite).where(Invite.code == clean).values(**values)
                            .execution_options(synchronize_session=False))
            await s.commit()
