"""Single-process production server: one shared camera/AI/GPIO pipeline."""
import config
from web_server import create_app


def main():
    from waitress import serve

    if config.WEB_HOST not in ("127.0.0.1", "::1", "localhost"):
        raise SystemExit("Set WEB_HOST=127.0.0.1; expose HTTPS through Caddy only.")
    if config.AUTH_ALLOW_HTTP:
        raise SystemExit("Set AUTH_ALLOW_HTTP=false for production.")
    app = create_app()
    try:
        # Each MJPEG client holds a thread. Never start multiple worker processes.
        serve(app, host=config.WEB_HOST, port=config.WEB_PORT, threads=16,
              clear_untrusted_proxy_headers=False, max_request_body_size=65536)
    finally:
        app.monitor.stop()


if __name__ == "__main__":
    main()
