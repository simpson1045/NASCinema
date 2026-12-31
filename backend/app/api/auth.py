"""Sign in, first-time setup, accounts and invite codes. Who may call what is
decided in app/guard.py: /api/users* is admins only, /api/auth/* needs a
session except login and redeem-invite."""

from __future__ import annotations

from fastapi import APIRouter, HTTPException, Request
from pydantic import BaseModel

from .. import auth

router = APIRouter(prefix="/api", tags=["auth"])


class Login(BaseModel):
    username: str = ""
    password: str = ""


class NewUser(Login):
    role: str = "user"


class Redeem(Login):
    code: str = ""


class Password(BaseModel):
    password: str = ""


class ChangePassword(BaseModel):
    current_password: str = ""
    new_password: str = ""


class Role(BaseModel):
    role: str = "user"


class NewInvite(BaseModel):
    role: str = "user"
    hours: int = auth.INVITE_HOURS


def _me(request: Request) -> dict:
    return request.state.user  # set by the guard


def _signed_in(user: dict) -> dict:
    return {"token": auth.create_session_token(user["id"], user["token_version"]),
            "user": auth.public_user(user)}


def _address(request: Request) -> str:
    """The reverse proxy names the real caller in X-Real-IP."""
    return request.headers.get("x-real-ip") or (request.client.host if request.client else "?")


def _not_too_often(address: str) -> None:
    if left := auth.wait_left(address):
        when = f"{left} seconds" if left < 90 else f"{round(left / 60)} minutes"
        raise HTTPException(429, f"Too many tries. Wait {when} and try again.",
                            headers={"Retry-After": str(left)})


@router.post("/auth/login")
async def login(req: Login, request: Request) -> dict:
    if not req.username.strip() or not req.password:
        raise HTTPException(400, "Username and password required")
    address = _address(request)
    _not_too_often(address)
    # Counted before the check, so a burst sent all at once is counted too.
    auth.missed(address)
    user = await auth.authenticate(req.username, req.password)
    if not user:
        raise HTTPException(401, "Invalid username or password")
    auth.cleared(address)
    return _signed_in(user)


@router.get("/auth/me")
async def me(request: Request) -> dict:
    return {"user": auth.public_user(_me(request))}


@router.post("/auth/refresh")
async def refresh(request: Request) -> dict:
    """A fresh 30 days, for a device that's being used."""
    return _signed_in(_me(request))


@router.get("/auth/media-token")
async def media_token(request: Request) -> dict:
    u = _me(request)
    return {"media_token": auth.create_media_token(u["id"], u["token_version"])}


@router.post("/auth/change-password")
async def change_password(req: ChangePassword, request: Request) -> dict:
    """Signs out every other device; the answer keeps this one signed in."""
    address = _address(request)
    _not_too_often(address)
    auth.missed(address)
    user = await auth.change_own_password(_me(request)["id"], req.current_password,
                                          req.new_password)
    auth.cleared(address)
    return _signed_in(user)


@router.post("/auth/redeem-invite")
async def redeem(req: Redeem, request: Request) -> dict:
    address = _address(request)
    _not_too_often(address)
    try:
        user = await auth.redeem_invite(req.code, req.username, req.password)
    except auth.BadCode:
        auth.missed(address)
        raise
    auth.cleared(address)
    return _signed_in(user)


@router.get("/setup/status")
async def setup_status() -> dict:
    return {"app": "NASCinema", "needs_setup": await auth.user_count() == 0}


@router.post("/setup/admin")
async def setup_admin(req: Login) -> dict:
    """The first account. Works once, while there are none."""
    if await auth.user_count():
        raise HTTPException(409, "Setup already completed")
    return _signed_in(await auth.create_user(req.username, req.password, "admin", first=True))


# --- admins -------------------------------------------------------------------

@router.get("/users")
async def users() -> dict:
    return {"users": await auth.list_users()}


@router.post("/users")
async def add_user(req: NewUser) -> dict:
    return {"user": auth.public_user(await auth.create_user(req.username, req.password, req.role))}


@router.get("/users/invites")
async def invites() -> dict:
    return {"invites": await auth.list_invites()}


@router.post("/users/invites")
async def add_invite(req: NewInvite, request: Request) -> dict:
    return await auth.create_invite(_me(request)["id"], req.role, req.hours)


@router.delete("/users/invites/{code}")
async def drop_invite(code: str) -> dict:
    return {"ok": await auth.delete_invite(code)}


@router.post("/users/{user_id}/password")
async def user_password(user_id: int, req: Password) -> dict:
    return {"user": auth.public_user(await auth.set_password(user_id, req.password))}


@router.post("/users/{user_id}/role")
async def user_role(user_id: int, req: Role) -> dict:
    return {"user": auth.public_user(await auth.set_role(user_id, req.role))}


@router.post("/users/{user_id}/revoke")
async def user_revoke(user_id: int) -> dict:
    return {"user": auth.public_user(await auth.revoke(user_id))}


@router.delete("/users/{user_id}")
async def drop_user(user_id: int, request: Request) -> dict:
    if user_id == _me(request)["id"]:
        raise HTTPException(400, "You can't delete your own account")
    await auth.delete_user(user_id)
    return {"ok": True}
