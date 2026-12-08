"""Local accounts, revocable sessions and persistent login throttling.

No actuator or runtime dependency: denying a request never touches hardware.
Run ``python security.py --help`` to provision accounts locally.
"""

import argparse
from contextlib import contextmanager
import getpass
import hashlib
import ipaddress
import math
import os
from pathlib import Path
import re
import secrets
import sqlite3
import threading
import time

from flask import g, jsonify, redirect, render_template, request
from werkzeug.middleware.proxy_fix import ProxyFix
from werkzeug.security import check_password_hash, generate_password_hash

import config

COOKIE = "fire_session"


def digest(value):
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


class AuthStore:
    def __init__(self, path, session_seconds=3600, clock=time.time):
        self.path = str(Path(path).resolve())
        Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self.session_seconds = max(60, int(session_seconds))
        self.clock = clock
        self.lock = threading.RLock()
        # Unknown accounts do the same password work as existing accounts.
        self.dummy_hash = generate_password_hash(secrets.token_urlsafe(32))
        with self.connect() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS users (
                    username TEXT PRIMARY KEY, password_hash TEXT NOT NULL,
                    role TEXT NOT NULL CHECK(role IN ('viewer','admin')));
                CREATE TABLE IF NOT EXISTS sessions (
                    token_hash TEXT PRIMARY KEY, username TEXT NOT NULL,
                    csrf TEXT NOT NULL, expires REAL NOT NULL);
                CREATE TABLE IF NOT EXISTS attempts (
                    key TEXT PRIMARY KEY, count INTEGER NOT NULL,
                    until REAL NOT NULL, blocked REAL NOT NULL);
            """)
        if os.name != "nt":
            os.chmod(self.path, 0o600)

    @contextmanager
    def connect(self):
        db = sqlite3.connect(self.path, timeout=10)
        db.row_factory = sqlite3.Row
        try:
            with db:
                yield db
        finally:
            db.close()

    def set_user(self, username, password, role):
        username = username.strip().lower()
        if not re.fullmatch(r"[a-z0-9_.-]{1,64}", username):
            raise ValueError("Username: 1-64 characters, a-z, 0-9, _, ., -.")
        if role not in ("viewer", "admin"):
            raise ValueError("Role must be viewer or admin.")
        if not isinstance(password, str) or not 6 <= len(password) <= 256:
            raise ValueError("Password must contain 6-256 characters.")
        password_hash = generate_password_hash(password)
        with self.lock, self.connect() as db:
            db.execute("INSERT OR REPLACE INTO users VALUES (?, ?, ?)",
                       (username, password_hash, role))
            db.execute("DELETE FROM sessions WHERE username = ?", (username,))

    def delete_user(self, username):
        with self.lock, self.connect() as db:
            db.execute("DELETE FROM sessions WHERE username = ?", (username,))
            db.execute("DELETE FROM users WHERE username = ?", (username,))

    def login(self, username, password, address):
        now = self.clock()
        # Keyed by account AND IP separately, so changing either cannot bypass both.
        keys = (("user:" + digest(username), 5), ("ip:" + digest(address), 20))
        with self.lock, self.connect() as db:
            db.execute("BEGIN IMMEDIATE")
            db.execute("DELETE FROM attempts WHERE until <= ?", (now,))
            db.execute("DELETE FROM sessions WHERE expires <= ?", (now,))
            buckets = {key: db.execute("SELECT * FROM attempts WHERE key = ?", (key,)).fetchone()
                       for key, _ in keys}
            wait = max((row["blocked"] - now for row in buckets.values() if row), default=0)
            if wait > 0:
                return None, max(1, math.ceil(wait))
            user = db.execute("SELECT * FROM users WHERE username = ?", (username,)).fetchone()
            valid = check_password_hash(user["password_hash"] if user else self.dummy_hash, password)
            if not user or not valid:
                for key, threshold in keys:
                    row = buckets[key]
                    count = row["count"] + 1 if row else 1
                    delay = min(300, 30 * 2 ** min(4, count - threshold)) if count >= threshold else 0
                    db.execute("INSERT OR REPLACE INTO attempts VALUES (?, ?, ?, ?)",
                               (key, count, row["until"] if row else now + 900, now + delay))
                return None, 0
            db.execute("DELETE FROM attempts WHERE key = ?", (keys[0][0],))
            # Bound active sessions per account, including abandoned mobile sessions.
            db.execute("DELETE FROM sessions WHERE token_hash IN (SELECT token_hash FROM sessions "
                       "WHERE username = ? ORDER BY expires DESC LIMIT -1 OFFSET 9)", (username,))
            token, csrf = secrets.token_urlsafe(32), secrets.token_urlsafe(32)
            expires = now + self.session_seconds
            db.execute("INSERT INTO sessions VALUES (?, ?, ?, ?)",
                       (digest(token), username, csrf, expires))
            return {"token": token, "csrf_token": csrf, "username": username,
                    "role": user["role"], "expires_at": expires}, 0

    def resolve(self, token):
        if not token or len(token) > 128:
            return None
        with self.connect() as db:
            row = db.execute("SELECT s.*, u.role FROM sessions s JOIN users u USING(username) "
                             "WHERE token_hash = ? AND expires > ?",
                             (digest(token), self.clock())).fetchone()
            return dict(row) if row else None

    def revoke(self, token):
        with self.connect() as db:
            db.execute("DELETE FROM sessions WHERE token_hash = ?", (digest(token),))


class LoopbackProxy:
    """Trust exactly one proxy only when the socket peer is local."""
    def __init__(self, app):
        self.app = app
        self.proxy = ProxyFix(app, x_for=1, x_proto=1, x_host=0, x_port=0, x_prefix=0)

    def __call__(self, environ, start_response):
        try:
            local = ipaddress.ip_address(environ.get("REMOTE_ADDR", "")).is_loopback
        except ValueError:
            local = False
        return (self.proxy if local else self.app)(environ, start_response)


def install_security(app, store):
    app.auth_store = store
    app.config.setdefault("AUTH_REQUIRE_HTTPS", not config.AUTH_ALLOW_HTTP)
    app.config["MAX_CONTENT_LENGTH"] = 64 * 1024
    if config.AUTH_TRUST_LOCAL_PROXY:
        app.wsgi_app = LoopbackProxy(app.wsgi_app)

    def error(message, status):
        return jsonify(ok=False, message=message), status

    def cookie_options():
        return dict(httponly=True, secure=app.config["AUTH_REQUIRE_HTTPS"],
                    samesite="Strict", path="/")

    @app.before_request
    def authorize():
        if app.config["AUTH_REQUIRE_HTTPS"] and not request.is_secure:
            return error("Kết nối HTTPS là bắt buộc.", 400)
        g.identity = None
        if request.method == "OPTIONS":
            return "", 204
        if request.endpoint in ("login_page", "login", "static") or request.endpoint is None:
            return None
        auth = request.headers.get("Authorization", "")
        bearer = auth.startswith("Bearer ")
        token = auth[7:] if bearer else request.cookies.get(COOKIE, "")
        identity = store.resolve(token)
        if not identity:
            if request.endpoint == "index":
                return redirect("/login")
            return error("Vui lòng đăng nhập lại.", 401)
        g.identity, g.auth_token = identity, token
        # Read-only by default; every state-changing endpoint needs admin, except logout.
        if request.method not in ("GET", "HEAD"):
            if request.endpoint != "logout" and identity["role"] != "admin":
                return error("Chức năng này yêu cầu quyền quản trị viên.", 403)
            if not bearer and not secrets.compare_digest(
                    request.headers.get("X-CSRF-Token", ""), identity["csrf"]):
                return error("Phiên không hợp lệ. Vui lòng tải lại trang.", 403)

    @app.after_request
    def security_headers(response):
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
        if request.is_secure:
            response.headers["Strict-Transport-Security"] = "max-age=31536000"
        return response

    @app.get("/login")
    def login_page():
        return render_template("login.html")

    @app.post("/api/auth/login")
    def login():
        # Browser login must be same-origin or explicitly allowed (mobile web).
        origin = request.headers.get("Origin")
        allowed = {request.host_url.rstrip("/")} | {
            item.strip().rstrip("/") for item in config.CORS_ALLOWED_ORIGINS.split(",") if item.strip()}
        if origin and origin.rstrip("/") not in allowed:
            return error("Nguồn yêu cầu không được phép.", 403)
        if not request.is_json:
            return error("Yêu cầu dữ liệu JSON.", 415)
        payload = request.get_json(silent=True)
        if not isinstance(payload, dict):
            return error("Dữ liệu không hợp lệ.", 400)
        username, password = payload.get("username", ""), payload.get("password", "")
        if (not isinstance(username, str) or not isinstance(password, str)
                or len(username) > 64 or len(password) > 256):
            return error("Thông tin đăng nhập không hợp lệ.", 400)
        result, retry = store.login(username.strip().lower(), password, request.remote_addr or "unknown")
        if retry:
            response, status = error("Đăng nhập sai quá nhiều lần. Vui lòng chờ rồi thử lại.", 429)
            response.headers["Retry-After"] = str(retry)
            return response, status
        if result is None:
            return error("Tên đăng nhập hoặc mật khẩu không đúng.", 401)
        # Never issue a bearer token to dashboard JS unless explicitly requested.
        mobile = payload.get("client") == "mobile"
        body = {key: value for key, value in result.items() if key != "token" or mobile}
        response = jsonify(ok=True, **body)
        previous = request.cookies.get(COOKIE)
        if previous:
            store.revoke(previous)
        if not mobile:
            response.set_cookie(COOKIE, result["token"], max_age=store.session_seconds, **cookie_options())
        return response

    @app.get("/api/auth/me")
    def me():
        identity = g.identity
        return jsonify(ok=True, username=identity["username"], role=identity["role"],
                       csrf_token=identity["csrf"], expires_at=identity["expires"])

    @app.post("/api/auth/logout")
    def logout():
        store.revoke(g.auth_token)
        response = jsonify(ok=True)
        response.delete_cookie(COOKIE, **cookie_options())
        return response


def main():
    parser = argparse.ArgumentParser(description="Manage local IoT accounts (no default password).")
    parser.add_argument("command", choices=("set-user", "delete-user", "list-users"))
    parser.add_argument("username", nargs="?")
    parser.add_argument("--role", choices=("admin", "viewer"), default="viewer")
    args = parser.parse_args()
    store = AuthStore(config.AUTH_DB_PATH)
    if args.command == "list-users":
        with store.connect() as db:
            for user in db.execute("SELECT username, role FROM users ORDER BY username"):
                print(user["username"], user["role"])
        return
    if not args.username:
        parser.error("username is required")
    username = args.username.strip().lower()
    if args.command == "delete-user":
        store.delete_user(username)
    else:
        password = getpass.getpass("Password (6-256 characters): ")
        if password != getpass.getpass("Repeat password: "):
            parser.error("Passwords do not match")
        try:
            store.set_user(username, password, args.role)
        except ValueError as exc:
            parser.error(str(exc))
    print("Account updated; previous sessions revoked.")


if __name__ == "__main__":
    main()
