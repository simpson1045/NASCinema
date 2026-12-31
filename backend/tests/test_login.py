"""Signing in, and what happens to everyone who hasn't. The real app with its
real guard, on an in-memory database."""
import re

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

pytest.importorskip("aiosqlite")

from app import auth, db, guard, main  # noqa: E402
from app.config import get_settings  # noqa: E402
from app.models import Invite, User  # noqa: E402

PW = "correct horse"


@pytest.fixture()
def client(monkeypatch):
    eng = create_async_engine("sqlite+aiosqlite://", poolclass=StaticPool,
                              connect_args={"check_same_thread": False})
    monkeypatch.setattr(db, "SessionLocal", async_sessionmaker(eng, expire_on_commit=False))
    monkeypatch.setattr(main, "startup_cleanup", lambda: None)
    s = get_settings()
    monkeypatch.setattr(s, "require_login", True)
    monkeypatch.setattr(s, "remote_token", "remote-key")
    monkeypatch.setattr(s, "secret_key", "a-secret-only-for-this-test-0123456789")
    auth._users.clear()
    auth._misses.clear()

    async def tables():
        async with eng.begin() as c:
            await c.run_sync(lambda sync: db.Base.metadata.create_all(
                sync, tables=[User.__table__, Invite.__table__]))

    with TestClient(main.fastapi_app) as c:
        c.portal.call(tables)
        yield c


def setup(c, name="matt"):
    r = c.post("/api/setup/admin", json={"username": name, "password": PW})
    assert r.status_code == 200, r.text
    return bearer(r)


def bearer(r):
    return {"Authorization": "Bearer " + r.json()["token"]}


def person(c, admin, name="dad", role="user"):
    code = c.post("/api/users/invites", json={"role": role}, headers=admin).json()["code"]
    r = c.post("/api/auth/redeem-invite", json={"code": code, "username": name, "password": PW})
    assert r.status_code == 200, r.text
    return bearer(r)


def media(c, who):
    return c.get("/api/auth/media-token", headers=who).json()["media_token"]


def api_routes():
    """Every endpoint there is, with something in place of the {names}."""
    fill = {"segment": "seg_00001.ts", "name": "x.vtt", "player": "ELKO",
            "platform": "windows", "code": "ABCD-EFGH"}
    for path, ways in main.fastapi_app.openapi()["paths"].items():
        for m in ways:
            yield m.upper(), re.sub(r"\{(\w+)\}", lambda g: fill.get(g[1], "7"), path)
    yield from (("GET", p) for p in ("/docs", "/redoc", "/openapi.json"))


# --- strangers ------------------------------------------------------------------

OPEN_TO_ALL = {
    ("GET", "/api/health"), ("GET", "/api/setup/status"), ("POST", "/api/setup/admin"),
    ("POST", "/api/auth/login"), ("POST", "/api/auth/redeem-invite"),
    ("GET", "/api/update/check"), ("GET", "/api/update/download/windows"), ("POST", "/cast/log"),
}


def test_a_stranger_gets_nothing_from_any_endpoint(client):
    setup(client)
    got_in = set()
    for m, p in api_routes():
        if (m, p) in OPEN_TO_ALL:
            continue
        r = client.request(m, p, headers={"Authorization": "Bearer made-up"})
        r2 = client.request(m, p + "?token=made-up")
        if not (r.status_code == r2.status_code == 401):
            got_in.add((m, p, r.status_code, r2.status_code))
    assert not got_in
    assert sum(1 for _ in api_routes()) > 60  # it really walked the app


def test_a_stranger_cannot_claim_the_server_twice(client):
    setup(client)
    r = client.post("/api/setup/admin", json={"username": "evil", "password": PW})
    assert r.status_code == 409
    assert client.get("/api/setup/status").json()["needs_setup"] is False


def test_odd_paths_do_not_get_around_it(client):
    setup(client)
    for p in ("/api", "/api/movies/", "/api/movies%2F", "/api/./movies", "/api/remote/../movies",
              "/api/%6Dovies", "/api/update/download/../../movies"):
        r = client.get(p, follow_redirects=True)
        assert r.status_code in (401, 404), (p, r.status_code)


def test_a_refusal_can_be_read_by_a_browser(client):
    r = client.get("/api/movies", headers={"Origin": "http://elsewhere"})
    assert r.status_code == 401 and r.headers["access-control-allow-origin"] == "*"
    r = client.options("/api/movies", headers={"Origin": "http://elsewhere",
                                               "Access-Control-Request-Method": "GET"})
    assert r.status_code == 200


# --- signing in -------------------------------------------------------------------

def test_sign_in_and_refresh(client):
    setup(client)
    assert client.post("/api/auth/login", json={"username": "matt", "password": "nope nope"}).status_code == 401
    assert client.post("/api/auth/login", json={"username": "nobody", "password": PW}).status_code == 401
    r = client.post("/api/auth/login", json={"username": " MATT ", "password": PW})
    assert r.json()["user"] == {"id": 1, "username": "matt", "role": "admin"}
    assert client.get("/api/auth/me", headers=bearer(r)).json()["user"]["username"] == "matt"
    assert client.get("/api/auth/me", headers=bearer(
        client.post("/api/auth/refresh", headers=bearer(r)))).status_code == 200


def test_guessing_gets_slow_but_only_for_the_guesser(client):
    setup(client)

    def tries(ip, pw):
        return client.post("/api/auth/login", json={"username": "matt", "password": pw},
                           headers={"X-Real-IP": ip}).status_code
    assert [tries("6.6.6.6", "wrong wrong") for _ in range(7)] == [401] * 5 + [429] * 2
    assert tries("6.6.6.6", PW) == 429
    assert tries("7.7.7.7", PW) == 200


def test_waits_double_up_to_fifteen_minutes(monkeypatch):
    clock = [1000.0]
    monkeypatch.setattr(auth.time, "monotonic", lambda: clock[0])
    auth._misses.clear()
    waits = []
    for _ in range(14):
        auth.missed("a")
        waits.append(auth.wait_left("a"))
    assert waits == [0, 0, 0, 0, 30, 60, 120, 240, 480, 900, 900, 900, 900, 900]
    clock[0] += 901
    assert auth.wait_left("a") == 0


def test_old_tokens_run_out(client, monkeypatch):
    me = setup(client)
    tok = media(client, me)
    import itsdangerous.timed as timed
    now = timed.time.time()
    monkeypatch.setattr(timed.time, "time", lambda: now + 8 * 86400)
    assert client.get("/api/stream/7/seg_x", params={"token": tok}).status_code == 401
    assert client.get("/api/subtitles/7/file/x.txt", params={"token": tok}).status_code == 401
    assert client.get("/api/auth/me", headers=me).status_code == 200
    monkeypatch.setattr(timed.time, "time", lambda: now + 31 * 86400)
    assert client.get("/api/auth/me", headers=me).status_code == 401


def test_new_password_signs_out_everything_else(client):
    me = setup(client)
    tok = media(client, me)
    url = "/api/subtitles/7/file/x.txt"  # past the guard this is a 400
    assert client.get(url, params={"token": tok}).status_code == 400
    bad = client.post("/api/auth/change-password", headers=me,
                      json={"current_password": "nope", "new_password": "battery staple"})
    assert bad.status_code == 403
    r = client.post("/api/auth/change-password", headers=me,
                    json={"current_password": PW, "new_password": "battery staple"})
    assert r.status_code == 200
    assert client.get("/api/auth/me", headers=me).status_code == 401
    assert client.get(url, params={"token": tok}).status_code == 401
    assert client.get("/api/auth/me", headers=bearer(r)).status_code == 200


# --- media tokens -------------------------------------------------------------------

def test_a_media_token_fetches_media_and_nothing_else(client, monkeypatch):
    me = setup(client)
    tok = media(client, me)
    assert client.get("/api/subtitles/7/file/x.txt", params={"token": tok}).status_code == 400
    reached = [(m, p) for m, p in api_routes() if (m, p) not in OPEN_TO_ALL
               and not guard.MEDIA.fullmatch(p)
               and (client.request(m, p, params={"token": tok}).status_code != 401
                    or client.request(m, p, headers={"Authorization": f"Bearer {tok}"}).status_code != 401)]
    assert reached == []
    # and only to read
    assert client.put("/api/stream/7/direct", params={"token": tok}).status_code == 401


def test_a_session_token_does_not_work_in_a_url(client):
    me = setup(client)
    raw = me["Authorization"].removeprefix("Bearer ")
    assert client.get("/api/auth/me", params={"token": raw}).status_code == 401


def test_every_piece_of_a_converted_movie_carries_the_token(client, monkeypatch, tmp_path):
    from app.api import stream
    pl = tmp_path / "index.m3u8"
    pl.write_bytes(b"#EXTM3U\n#EXTINF:6.000,\nseg_00000.ts\n#EXTINF:2.000,\nseg_00001.ts\n#EXT-X-ENDLIST\n")

    async def decided(*_a, **_k):
        return type("F", (), {"path": "x", "duration": 8})(), {"mode": "transcode"}
    monkeypatch.setattr(stream, "_file_and_decision", decided)
    monkeypatch.setattr(stream, "get_or_start", lambda *a: type("S", (), {"playlist": pl})())
    me = setup(client)
    tok = media(client, me)
    lines = client.get("/api/stream/7/master.m3u8", params={"token": tok}).text.splitlines()
    pieces = [x for x in lines if x.startswith("seg_")]
    assert pieces == [f"seg_0000{i}.ts?token={tok}" for i in (0, 1)]
    plain = client.get("/api/stream/7/master.m3u8", headers=me).text
    assert "token" not in plain
    assert client.get("/api/stream/7/" + pieces[0].replace("seg_00000", "seg_x")).status_code == 401


# --- people -----------------------------------------------------------------------------

USERS_MAY = {
    ("POST", "/api/auth/login"), ("POST", "/api/auth/redeem-invite"), ("POST", "/api/setup/admin"),
    ("POST", "/api/auth/refresh"), ("POST", "/api/auth/change-password"),
    ("PUT", "/api/progress/7"), ("PUT", "/api/watchlist/7"), ("DELETE", "/api/watchlist/7"),
    ("POST", "/api/flags"), ("PATCH", "/api/flags/7"), ("POST", "/api/renderer/wake"),
    ("PUT", "/api/subtitles/7/offset"), ("POST", "/api/subtitles/7/download"),
}


def test_every_change_is_for_admins_unless_listed(client):
    """A new endpoint that changes something has to be put on one side."""
    for m, p in api_routes():
        if m == "GET" or p.startswith(("/api/remote/", "/cast/")):
            continue
        assert guard._needs_admin(m, p) != ((m, p) in USERS_MAY), (m, p)


def test_regular_people_cannot_do_admin_things(client):
    admin = setup(client)
    dad = person(client, admin)
    assert client.get("/api/auth/me", headers=dad).json()["user"]["role"] == "user"
    for m, p in [("GET", "/api/users"), ("POST", "/api/users/invites"), ("POST", "/api/users/2/role"),
                 ("POST", "/api/scan"), ("POST", "/api/track-manager/confirm"), ("PATCH", "/api/movies/7"),
                 ("DELETE", "/cast/log"), ("GET", "/openapi.json")]:
        assert client.request(m, p, headers=dad).status_code == 403, (m, p)
    assert client.get("/api/users", headers=admin).status_code == 200


def test_invite_codes_work_once(client):
    admin = setup(client)
    code = client.post("/api/users/invites", json={}, headers=admin).json()["code"]
    assert re.fullmatch(r"[A-Z2-9]{4}-[A-Z2-9]{4}", code)

    def use(name, c=code):
        return client.post("/api/auth/redeem-invite", json={"code": c, "username": name, "password": PW})
    assert use("Matt").status_code == 400  # taken: the code isn't used up
    assert use("dad", code.lower().replace("-", " ")).status_code == 200
    assert use("mom").status_code == 400
    assert client.get("/api/users/invites", headers=admin).json()["invites"] == []


def test_an_expired_code_is_no_good(client, monkeypatch):
    admin = setup(client)
    code = client.post("/api/users/invites", json={"hours": 1}, headers=admin).json()["code"]
    real = auth._now
    monkeypatch.setattr(auth, "_now", lambda: real() + auth.timedelta(hours=2))
    r = client.post("/api/auth/redeem-invite", json={"code": code, "username": "dad", "password": PW})
    assert r.status_code == 400 and "expired" in r.json()["detail"]


def test_there_is_always_an_admin(client):
    admin = setup(client)
    person(client, admin)
    assert client.post("/api/users/1/role", json={"role": "user"}, headers=admin).status_code == 400
    assert client.delete("/api/users/1", headers=admin).status_code == 400
    assert client.delete("/api/users/2", headers=admin).status_code == 200


def test_removing_someone_ends_their_session(client):
    admin = setup(client)
    dad = person(client, admin)
    assert client.get("/api/auth/me", headers=dad).status_code == 200
    client.post("/api/users/2/revoke", headers=admin)
    assert client.get("/api/auth/me", headers=dad).status_code == 401
    mom = person(client, admin, "mom")
    client.delete("/api/users/3", headers=admin)
    assert client.get("/api/auth/me", headers=mom).status_code == 401


# --- the things that aren't people ------------------------------------------------------

def test_the_remote_control_key(client):
    setup(client)
    key = {"X-Remote-Token": "remote-key"}
    assert client.get("/api/remote/players", headers=key).status_code == 200
    assert client.get("/api/remote/players").status_code == 401
    assert client.post("/api/renderer/wake", headers=key).status_code == 404  # let in; no PC set up here
    assert client.post("/api/renderer/wake", headers={"X-Remote-Token": "x"}).status_code == 401
    assert client.get("/api/movies", headers=key).status_code == 401  # that's all it opens


def test_the_live_connection_wants_a_session(client):
    me = setup(client)
    raw = me["Authorization"].removeprefix("Bearer ")
    ask = lambda sent: client.portal.call(guard.socket_allowed, sent)  # noqa: E731
    assert ask({"token": raw}) is True
    for bad in (None, {}, "x", {"token": ""}, {"token": 5}, {"token": media(client, me)}):
        assert ask(bad) is False


def test_before_the_switch_is_flipped(client, monkeypatch):
    """Older apps keep working, and the sign-in screens already work."""
    me = setup(client)
    monkeypatch.setattr(get_settings(), "require_login", False)
    assert client.get("/api/subtitles/7/file/x.txt").status_code == 400  # past the guard
    assert client.get("/api/auth/me", headers=me).status_code == 200
    assert client.get("/api/auth/me").status_code == 401
    assert client.get("/api/users").status_code == 401
    assert client.portal.call(guard.socket_allowed, None) is True


def test_login_is_on_unless_someone_turns_it_off():
    from app.config import Settings
    assert Settings.model_fields["require_login"].default is True
