import pytest

import config
from security import AuthStore
from web_server import create_app


@pytest.fixture
def admin_client(tmp_path, monkeypatch):
    """Existing hardware integration tests exercise the real authorization path."""
    monkeypatch.setattr(config, "TELEGRAM_ENABLED", False)
    store = AuthStore(tmp_path / "auth.sqlite3")
    store.set_user("admin", "test-password-123", "admin")

    def make(monitor):
        app = create_app(monitor, auth_store=store)
        app.config["AUTH_REQUIRE_HTTPS"] = False
        client = app.test_client()
        result = client.post("/api/auth/login", json={
            "username": "admin", "password": "test-password-123", "client": "mobile"})
        assert result.status_code == 200
        client.environ_base["HTTP_AUTHORIZATION"] = "Bearer " + result.json["token"]
        return client

    return make
