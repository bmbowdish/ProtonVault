"""Local-only HTTP API for ProtonVault. No dependencies or network telemetry."""
from __future__ import annotations

import json
import pathlib
import secrets
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from . import core

WEB = pathlib.Path(__file__).resolve().parent.parent / "web"
MAX_REQUEST = 256_000


def serve(port: int = 8765, open_browser: bool = True):
    csrf = secrets.token_urlsafe(32)

    class Handler(BaseHTTPRequestHandler):
        server_version = "ProtonVault/0.1"

        def end_headers(self):
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Security-Policy",
                             "default-src 'none'; script-src 'self'; style-src 'self'; "
                             "connect-src 'self'; img-src 'self' data:; font-src 'self'; "
                             "base-uri 'none'; frame-ancestors 'none'; form-action 'none'")
            super().end_headers()

        def guarded(self) -> bool:
            host = self.headers.get("Host", "").split(":")[0].lower()
            if host not in ("127.0.0.1", "localhost"):
                self.send_error(403)
                return False
            return True

        def respond(self, status: int, body: bytes, kind: str, download: str | None = None):
            self.send_response(status)
            self.send_header("Content-Type", kind)
            if download:
                self.send_header("Content-Disposition", 'attachment; filename="' + download + '"')
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def json(self, status: int, data: object):
            self.respond(status, json.dumps(data, ensure_ascii=False).encode("utf-8"),
                         "application/json; charset=utf-8")

        def do_GET(self):
            if not self.guarded():
                return
            parsed = urllib.parse.urlsplit(self.path)
            params = urllib.parse.parse_qs(parsed.query)
            p = lambda key: params.get(key, [""])[0]
            try:
                if parsed.path == "/api/state":
                    games = core.game_names()
                    self.json(200, {
                        "csrf": csrf,
                        "users": core.users(),
                        "games": [{"appid": appid, "name": name,
                                   "presets": len(core.profiles_for(appid))}
                                  for appid, name in games.items()]})
                    return
                if parsed.path == "/api/game":
                    appid = core.game_id(p("appid"))
                    live = None
                    current_error = ""
                    try:
                        live = core.current(appid, p("steam_user") or None)
                    except (core.VaultError, OSError) as exc:
                        current_error = str(exc)
                    self.json(200, {"appid": appid,
                                    "presets": core.profiles_for(appid),
                                    "current": live,
                                    "current_error": current_error})
                    return
                if parsed.path == "/api/export":
                    if p("token") != csrf:
                        self.send_error(403)
                        return
                    appid = core.game_id(p("appid"))
                    preset_id = p("id")
                    data = core.export_profile(appid, preset_id)
                    self.respond(200, (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode(),
                                 "application/json; charset=utf-8",
                                 f"protonvault-{appid}-{preset_id[:8]}.json")
                    return
                static = {"/": ("index.html", "text/html; charset=utf-8"),
                          "/assets/app.js": ("app.js", "text/javascript; charset=utf-8"),
                          "/assets/style.css": ("style.css", "text/css; charset=utf-8")}
                if parsed.path in static:
                    filename, content_type = static[parsed.path]
                    self.respond(200, (WEB / filename).read_bytes(), content_type)
                    return
                self.send_error(404)
            except (core.VaultError, OSError, ValueError, json.JSONDecodeError) as error:
                self.json(400, {"error": str(error)})

        def do_POST(self):
            if not self.guarded():
                return
            origin = self.headers.get("Origin", "")
            port = self.server.server_address[1]
            if origin not in (f"http://127.0.0.1:{port}", f"http://localhost:{port}"):
                self.send_error(403)
                return
            if self.headers.get("X-ProtonVault-Token") != csrf:
                self.send_error(403)
                return
            if self.path != "/api/action":
                self.send_error(404)
                return
            try:
                length = int(self.headers.get("Content-Length", "-1"))
                if not 0 <= length <= MAX_REQUEST:
                    self.send_error(413)
                    return
                data = json.loads(self.rfile.read(length))
                if not isinstance(data, dict):
                    raise core.VaultError("Expected an object")
                action = data.get("action")
                appid = core.game_id(data.get("appid"))
                if action == "save":
                    name = data.get("name", "")
                    game_name = data.get("game_name", "Steam game")
                    profile = core.save_profile({
                        "appid": appid, "name": name, "game_name": game_name,
                        "launch_options": data.get("launch_options", ""),
                        "compat_tool": data.get("compat_tool", ""),
                        "executable_name": data.get("executable_name", "")})
                    result = {"preset": profile}
                elif action == "capture":
                    live = core.current(appid, data.get("steam_user") or None)
                    profile = core.save_profile({
                        "appid": appid, "name": data.get("name", ""),
                        "game_name": data.get("game_name", "Steam game"),
                        "launch_options": live["launch_options"],
                        "compat_tool": live["compat_tool"],
                        "executable_name": data.get("executable_name", "")})
                    result = {"preset": profile}
                elif action == "import":
                    result = {"preset": core.import_profile(data.get("preset"), appid)}
                elif action == "delete":
                    core.delete_profile(appid, data.get("id", ""))
                    result = {"deleted": True}
                elif action == "apply":
                    result = core.apply_profile(appid, data.get("id", ""),
                                                data.get("steam_user") or None)
                else:
                    raise core.VaultError("Unknown action")
                self.json(200, result)
            except (core.VaultError, OSError, ValueError, TypeError, json.JSONDecodeError) as error:
                self.json(400, {"error": str(error)})

    with ThreadingHTTPServer(("127.0.0.1", port), Handler) as server:
        url = f"http://127.0.0.1:{server.server_address[1]}/"
        print("ProtonVault ready:", url, flush=True)
        if open_browser:
            webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
