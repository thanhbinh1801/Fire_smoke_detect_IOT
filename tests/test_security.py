from unittest.mock import Mock

import pytest

import config
from notifier import TelegramNotifier
from security import AuthStore
from web_server import create_app

PASSWORD = "correct-password-123"


@pytest.fixture
def secured(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "AUTH_ALLOW_HTTP", False)
    monkeypatch.setattr(config, "CORS_ALLOWED_ORIGINS", "")
    now = [1000.0]
    store = AuthStore(tmp_path / "auth.sqlite3", session_seconds=60, clock=lambda: now[0])
    store.set_user("admin", PASSWORD, "admin")
    store.set_user("viewer", PASSWORD, "viewer")
    monitor = Mock()
    monitor.get_status.return_value = {"status": "running", "servo": {}, "pump": {}, "auto_armed": False}
    monitor.get_settings.return_value = {}
    monitor.get_latest_jpeg.return_value = b"jpeg"
    for name in ("camera_action", "servo_action", "nozzle_action", "pump_action",
                 "set_auto_arm", "test_telegram", "update_settings", "clear_history"):
        getattr(monitor, name).return_value = True, "ok"
    app = create_app(monitor, auth_store=store)
    app.config["TESTING"] = True
    return app, store, monitor, now


def login(client, user="admin", mobile=False, password=PASSWORD, **kwargs):
    return client.post("/api/auth/login", base_url="https://localhost", json={
        "username": user, "password": password, "client": "mobile" if mobile else "web"}, **kwargs)


READS = ["/api/status", "/api/settings", "/api/snapshot", "/video_feed", "/camera-view", "/api/auth/me"]
WRITES = [
    ("/api/camera/autofocus", {}), ("/api/servo", {"action": "left"}),
    ("/api/nozzle", {"action": "aim", "u": .5, "v": .5}),
    ("/api/pump", {"action": "on"}), ("/api/pump", {"action": "stop"}),
    ("/api/pump/arm", {"armed": True}), ("/api/telegram/test", {}),
    ("/api/settings", {"gamma": 1.1}), ("/api/history/clear", {}), ("/api/restart", {}),
]


@pytest.mark.parametrize("path", READS)
def test_private_reads_require_login(secured, path):
    app, _, monitor, _ = secured
    assert app.test_client().get(path, base_url="https://localhost").status_code == 401
    assert not monitor.mock_calls


@pytest.mark.parametrize("path,payload", WRITES)
def test_anonymous_and_viewer_cannot_actuate_or_modify(secured, path, payload):
    app, _, monitor, _ = secured
    client = app.test_client()
    assert client.post(path, json=payload, base_url="https://localhost").status_code == 401
    result = login(client, "viewer", mobile=True)
    assert result.status_code == 200
    response = client.post(path, json=payload, base_url="https://localhost",
                           headers={"Authorization": "Bearer " + result.json["token"]})
    assert response.status_code == 403
    assert not monitor.mock_calls


@pytest.mark.parametrize("path,payload", WRITES)
def test_admin_controls_remain_available(secured, path, payload):
    app, _, monitor, _ = secured
    client = app.test_client()
    result = login(client, mobile=True)
    response = client.post(path, json=payload, base_url="https://localhost",
                           headers={"Authorization": "Bearer " + result.json["token"]})
    assert response.status_code == 200
    assert monitor.mock_calls


def test_cookie_security_csrf_expiry_logout_and_no_password_leak(secured):
    app, store, monitor, now = secured
    client = app.test_client()
    result = login(client)
    cookie = result.headers["Set-Cookie"]
    assert all(flag in cookie for flag in ("Secure", "HttpOnly", "SameSite=Strict"))
    assert "token" not in result.json
    assert "password" not in result.get_data(as_text=True)
    assert client.get("/", base_url="https://localhost").status_code == 200
    assert client.post("/api/pump", json={}, base_url="https://localhost").status_code == 403
    assert not monitor.mock_calls
    csrf = result.json["csrf_token"]
    assert client.post("/api/auth/logout", headers={"X-CSRF-Token": csrf},
                       base_url="https://localhost").status_code == 200
    assert client.get("/api/status", base_url="https://localhost").status_code == 401
    result = login(client, mobile=True)
    token = result.json["token"]
    assert store.resolve(token)
    now[0] += 61
    assert store.resolve(token) is None
    assert client.get("/api/status", base_url="https://localhost",
                      headers={"Authorization": "Bearer " + token}).status_code == 401


def test_viewer_reads_and_can_logout(secured):
    app, _, monitor, _ = secured
    client = app.test_client()
    result = login(client, "viewer")
    assert client.get("/api/status", base_url="https://localhost").status_code == 200
    page = client.get("/", base_url="https://localhost").get_data(as_text=True)
    assert "const isAdmin = false" in page
    assert client.post("/api/auth/logout", base_url="https://localhost",
                       headers={"X-CSRF-Token": result.json["csrf_token"]}).status_code == 200


def test_password_change_and_role_change_revoke_sessions(secured):
    app, store, _, _ = secured
    client = app.test_client()
    token = login(client, mobile=True).json["token"]
    store.set_user("admin", "replacement-password-123", "viewer")
    assert store.resolve(token) is None
    assert login(client).status_code == 401
    result = login(client, password="replacement-password-123", mobile=True)
    assert result.json["role"] == "viewer"
    store.delete_user("admin")
    assert store.resolve(result.json["token"]) is None


def test_sessions_store_only_token_hash_and_password_hash(secured):
    app, store, _, _ = secured
    result = login(app.test_client(), mobile=True)
    with store.connect() as db:
        user = db.execute("SELECT * FROM users WHERE username='admin'").fetchone()
        row = db.execute("SELECT * FROM sessions").fetchone()
    assert user["password_hash"] != PASSWORD
    assert user["password_hash"].startswith("scrypt:")
    assert result.json["token"] not in str(dict(row))


def test_account_throttle_survives_restart_ip_rotation_and_recovers(secured):
    _, store, _, now = secured
    for i in range(5):
        assert store.login("admin", "wrong", f"192.0.2.{i}") == (None, 0)
    restarted = AuthStore(store.path, clock=lambda: now[0])
    result, retry = restarted.login("admin", PASSWORD, "192.0.2.100")
    assert result is None and retry == 30
    now[0] += 31
    assert restarted.login("admin", "wrong", "192.0.2.101") == (None, 0)
    assert restarted.login("admin", PASSWORD, "192.0.2.102")[1] == 60
    now[0] += 61
    assert restarted.login("admin", PASSWORD, "192.0.2.103")[0]["role"] == "admin"


def test_ip_throttle_prevents_username_rotation(secured):
    _, store, _, _ = secured
    for i in range(20):
        assert store.login(f"unknown-{i}", "wrong", "192.0.2.5") == (None, 0)
    result, retry = store.login("admin", PASSWORD, "192.0.2.5")
    assert result is None and retry == 30


def test_http_429_and_generic_unknown_account_error(secured):
    app, _, _, _ = secured
    client = app.test_client()
    existing = login(client, password="wrong")
    missing = login(client, user="missing", password="wrong")
    assert existing.status_code == missing.status_code == 401
    assert existing.json == missing.json
    for _ in range(4):
        login(client, password="wrong")
    limited = login(client)
    assert limited.status_code == 429 and limited.headers["Retry-After"] == "30"


def test_http_and_forged_remote_proxy_headers_rejected(secured):
    app, _, _, _ = secured
    client = app.test_client()
    assert client.get("/login").status_code == 400
    assert client.get("/login", environ_overrides={"REMOTE_ADDR": "192.0.2.1"},
                      headers={"X-Forwarded-Proto": "https"}).status_code == 400
    response = client.get("/login", headers={"X-Forwarded-Proto": "https"})
    assert response.status_code == 200
    assert "Strict-Transport-Security" in response.headers


def test_cross_site_login_and_cookie_post_rejected(secured):
    app, _, monitor, _ = secured
    client = app.test_client()
    assert login(client, headers={"Origin": "https://evil.example"}).status_code == 403
    login(client)
    assert client.post("/api/pump", base_url="https://localhost", json={"action":"on"},
                       headers={"Origin":"https://evil.example"}).status_code == 403
    assert not monitor.mock_calls


def test_open_stream_stops_after_token_revocation(secured):
    app, store, monitor, _ = secured
    client = app.test_client()
    token = login(client, mobile=True).json["token"]

    def frames():
        yield b"first"
        store.revoke(token)
        yield b"private-after-logout"

    monitor.stream.side_effect = frames
    response = client.get("/video_feed", base_url="https://localhost",
                          headers={"Authorization": "Bearer " + token})
    assert response.get_data() == b"first"


def test_camera_webview_sets_private_cookie_without_url_token(secured):
    app, _, _, _ = secured
    client = app.test_client()
    token = login(client, mobile=True).json["token"]
    response = client.get("/camera-view", base_url="https://localhost",
                          headers={"Authorization": "Bearer " + token})
    assert response.status_code == 200
    assert "HttpOnly" in response.headers["Set-Cookie"]
    assert token not in response.get_data(as_text=True)
    assert client.get("/api/snapshot", base_url="https://localhost").status_code == 200


@pytest.mark.parametrize("command", ["/photo", "/snap", "/anh", "/status", "/photo@mybot", "/start", "/id"])
def test_telegram_rejects_other_chats_without_network_or_config_mutation(monkeypatch, command):
    monkeypatch.setenv("TELEGRAM_BOT_TOKEN", "test-token")
    monkeypatch.setenv("TELEGRAM_CHAT_ID", "1234")
    monkeypatch.setattr("urllib.request.urlopen", Mock(side_effect=AssertionError("No network")))
    bot = TelegramNotifier(start_listener=False)
    bot._handle_photo_command = Mock()
    bot._handle_status_command = Mock()
    bot._send_text_message = Mock()
    bot._handle_command("9999", command)
    assert not bot._handle_photo_command.called
    assert not bot._handle_status_command.called
    assert not bot._send_text_message.called
    bot._handle_command("1234", command)
    assert (bot._handle_photo_command.called or bot._handle_status_command.called
            or bot._send_text_message.called)


def test_empty_telegram_chat_never_auto_binds(monkeypatch):
    monkeypatch.setenv("TELEGRAM_BOT_TOKEN", "test-token")
    monkeypatch.setenv("TELEGRAM_CHAT_ID", "")
    monkeypatch.setattr(config, "TELEGRAM_CHAT_ID", "")
    monkeypatch.setattr("urllib.request.urlopen", Mock(side_effect=AssertionError("No network")))
    bot = TelegramNotifier(start_listener=False)
    bot._handle_command("9999", "/start")
    assert bot.chat_id == "" and not bot.is_configured
    assert bot.notify("fire", None, []) is False
    assert bot.send_test()[0] is False
