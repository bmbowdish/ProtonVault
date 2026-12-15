"""ProtonVault core: portable presets and conservative Steam VDF editing.

Only standard-library dependencies. Never rewrites Steam's entire VDF tree:
only the exact scalar token for an existing key, or adds LaunchOptions to
an existing per-game node. Steam must be closed before apply.
"""
from __future__ import annotations

import datetime as dt
import json
import os
import pathlib
import re
import secrets
import shutil
import subprocess
import tempfile
from dataclasses import dataclass
from typing import Optional

SCHEMA = "protonvault.preset.v1"
MAX_FILE = 64_000_000


class VaultError(Exception):
    pass


@dataclass
class Token:
    value: str
    start: int
    end: int


@dataclass
class Entry:
    key: str
    value: object
    token: Optional[Token] = None


@dataclass
class Node:
    entries: list[Entry]
    closing: int = -1


def decode(token: str) -> str:
    if token.startswith('"') and token.endswith('"'):
        return re.sub(r'\\(["\\])', lambda m: m.group(1), token[1:-1])
    return token


def quote(text: str) -> str:
    if "\x00" in text:
        raise VaultError("NUL is not allowed in a VDF value")
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def parse_vdf(data: str) -> Node:
    tokens = []
    pos = 0
    while pos < len(data):
        if data[pos].isspace():
            pos += 1
            continue
        if data.startswith("//", pos):
            p = data.find("\n", pos)
            pos = len(data) if p < 0 else p + 1
            continue
        begin = pos
        if data[pos] in "{}":
            pos += 1
        elif data[pos] == '"':
            pos += 1
            while pos < len(data):
                if data[pos] == "\\":
                    pos += 2
                elif data[pos] == '"':
                    pos += 1
                    break
                else:
                    pos += 1
            if data[pos - 1] != '"':
                raise VaultError("Unterminated quoted Steam VDF value")
        else:
            while pos < len(data) and not data[pos].isspace() and data[pos] not in '{}"':
                pos += 1
            if pos == begin:
                raise VaultError("Unsupported Steam VDF syntax")
        tokens.append(Token(decode(data[begin:pos]), begin, pos))

    def read(index: int, inside: bool):
        result = Node([])
        while index < len(tokens):
            key = tokens[index]
            if key.value == "}":
                if not inside:
                    raise VaultError("Unexpected closing brace")
                result.closing = key.start
                return result, index + 1
            if key.value == "{":
                raise VaultError("Unexpected opening brace")
            index += 1
            if index >= len(tokens):
                raise VaultError("Missing VDF value")
            value = tokens[index]
            if value.value == "{":
                nested, index = read(index + 1, True)
                result.entries.append(Entry(key.value, nested))
            elif value.value == "}":
                raise VaultError("Missing VDF value before closing brace")
            else:
                result.entries.append(Entry(key.value, value.value, value))
                index += 1
        if inside:
            raise VaultError("Unterminated VDF block")
        return result, index

    result, _ = read(0, False)
    return result


def lookup(root: Node, parts: list[str]) -> Optional[Entry]:
    node = root
    for i, key in enumerate(parts):
        found = next((e for e in reversed(node.entries) if e.key.casefold() == key.casefold()), None)
        if found is None:
            return None
        if i == len(parts) - 1:
            return found
        if not isinstance(found.value, Node):
            return None
        node = found.value
    return None


def scalar(data: str, parts: list[str]) -> Optional[str]:
    entry = lookup(parse_vdf(data), parts)
    return entry.value if entry and isinstance(entry.value, str) else None


def replace_scalar(data: str, parts: list[str], value: str, add_leaf: bool = False) -> str:
    tree = parse_vdf(data)
    entry = lookup(tree, parts)
    if entry and entry.token and isinstance(entry.value, str):
        return data[:entry.token.start] + quote(value) + data[entry.token.end:]
    parent = lookup(tree, parts[:-1])
    if not add_leaf or not parent or not isinstance(parent.value, Node) or parent.value.closing < 0:
        raise VaultError("Steam configuration field not found: " + "/".join(parts))
    closing = parent.value.closing
    line = data.rfind("\n", 0, closing) + 1
    indent = data[line:closing]
    if indent.strip():
        raise VaultError("Cannot safely insert into this VDF layout")
    addition = indent + "\t" + quote(parts[-1]) + "\t" + quote(value) + "\n"
    return data[:line] + addition + data[line:]



def replace_game_launch(data: str, appid: str, options: str) -> str:
    """Replace launch options, creating only the missing game entry if necessary."""
    tree = parse_vdf(data)
    for root in (APP_ROOT, ["Software", "Valve", "Steam", "apps"]):
        found = lookup(tree, root + [appid])
        if found and isinstance(found.value, Node):
            return replace_scalar(data, root + [appid, "LaunchOptions"], options, add_leaf=True)
        parent = lookup(tree, root)
        if not parent or not isinstance(parent.value, Node):
            continue
        closing = parent.value.closing
        if closing < 0:
            raise VaultError("Malformed Steam apps block")
        line = data.rfind("\n", 0, closing) + 1
        indent = data[line:closing]
        if indent.strip():
            raise VaultError("Cannot safely add this Steam game")
        child = indent + "\t"
        addition = (child + quote(appid) + "\n" + child + "{\n"
                    + child + "\t" + quote("LaunchOptions") + "\t" + quote(options) + "\n"
                    + child + "}\n")
        return data[:line] + addition + data[line:]
    raise VaultError("Cannot locate Steam's per-game settings block")


def home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("PROTONVAULT_HOME", pathlib.Path.home() / "Library/Application Support/ProtonVault"))


def steam_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("PROTONVAULT_STEAM_HOME", pathlib.Path.home() / "Library/Application Support/Steam"))


def read_text(path: pathlib.Path) -> str:
    try:
        if path.stat().st_size > MAX_FILE:
            raise VaultError(f"VDF file too large: {path.name}")
        return path.read_text(encoding="utf-8-sig")
    except FileNotFoundError as e:
        raise VaultError(f"Steam file not found: {path.name}") from e
    except UnicodeError as e:
        raise VaultError(f"Cannot decode Steam file: {path.name}") from e


def users() -> list[str]:
    return sorted(p.parent.parent.name for p in (steam_home() / "userdata").glob("*/config/localconfig.vdf"))


def localconfig(user: Optional[str] = None) -> pathlib.Path:
    available = users()
    if user and (not user.isdecimal() or user not in available):
        raise VaultError("Steam user not found")
    if not user and len(available) != 1:
        raise VaultError("Select a Steam user: " + (", ".join(available) or "no Steam localconfig.vdf found"))
    return steam_home() / "userdata" / (user or available[0]) / "config/localconfig.vdf"


APP_ROOT = ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps"]
TOOL_ROOT = ["InstallConfigStore", "Software", "Valve", "Steam", "CompatToolMapping"]


def find_app_root(data: str, appid: str) -> list[str]:
    for parts in (APP_ROOT, ["Software", "Valve", "Steam", "apps"]):
        if lookup(parse_vdf(data), parts + [appid]):
            return parts
    raise VaultError(f"Steam user configuration has no entry for AppID {appid}")


def find_tool_root(data: str, appid: str) -> Optional[list[str]]:
    for parts in (TOOL_ROOT, ["Software", "Valve", "Steam", "CompatToolMapping"]):
        if lookup(parse_vdf(data), parts + [appid]):
            return parts
    return None


def game_id(value: object) -> str:
    text = str(value)
    if not re.fullmatch(r"[1-9][0-9]{0,11}", text):
        raise VaultError("Steam AppID must be a positive numeric ID")
    return text


def game_names() -> dict[str, str]:
    root = steam_home()
    libraries = {root}
    libfile = root / "steamapps/libraryfolders.vdf"
    if libfile.exists():
        try:
            tree = parse_vdf(read_text(libfile))
            lib = lookup(tree, ["libraryfolders"])
            if lib and isinstance(lib.value, Node):
                for folder in lib.value.entries:
                    if folder.key.isdecimal() and isinstance(folder.value, Node):
                        path = next((e.value for e in folder.value.entries if e.key.lower() == "path" and isinstance(e.value, str)), None)
                        if path:
                            libraries.add(pathlib.Path(path))
        except (VaultError, OSError):
            pass
    games: dict[str, str] = {}
    for folder in libraries:
        for path in (folder / "steamapps").glob("appmanifest_*.acf"):
            try:
                entry = lookup(parse_vdf(read_text(path)), ["AppState"])
                if not entry or not isinstance(entry.value, Node):
                    continue
                attrs = {e.key.lower(): e.value for e in entry.value.entries if isinstance(e.value, str)}
                if attrs.get("appid") and attrs.get("name"):
                    games[game_id(attrs["appid"])] = attrs["name"]
            except (VaultError, OSError):
                continue
    for directory in (home() / "presets").glob("*"):
        if directory.is_dir() and directory.name.isdecimal() and directory.name not in games:
            profiles = profiles_for(directory.name)
            if profiles:
                games[directory.name] = profiles[0]["game_name"]
    return dict(sorted(games.items(), key=lambda p: p[1].casefold()))


def current(appid: object, user: Optional[str] = None) -> dict:
    appid = game_id(appid)
    config = read_text(localconfig(user))
    try:
        app_root = find_app_root(config, appid)
        launch = scalar(config, app_root + [appid, "LaunchOptions"]) or ""
    except VaultError:
        # A newly installed game can have no per-game VDF entry yet.
        launch = ""
    compat = ""
    tool_path = steam_home() / "config/config.vdf"
    if tool_path.exists():
        tdata = read_text(tool_path)
        troot = find_tool_root(tdata, appid)
        if troot:
            compat = scalar(tdata, troot + [appid, "name"]) or ""
    return {"appid": appid, "launch_options": launch, "compat_tool": compat}


def ensure_profile(value: object) -> dict:
    if not isinstance(value, dict) or value.get("schema") != SCHEMA:
        raise VaultError("Unsupported preset format")
    appid = game_id(value.get("appid", ""))
    fields = ("name", "game_name", "launch_options", "compat_tool", "executable_name")
    for field in fields:
        if not isinstance(value.get(field), str) or len(value[field]) > (65536 if field == "launch_options" else 512):
            raise VaultError("Invalid preset field: " + field)
    if not value["name"].strip() or not value["game_name"].strip():
        raise VaultError("Preset name and game name are required")
    if value["executable_name"] and (pathlib.PurePath(value["executable_name"]).name != value["executable_name"] or "\\" in value["executable_name"] or "/" in value["executable_name"]):
        raise VaultError("Executable must be a filename only")
    if "\x00" in value["launch_options"]:
        raise VaultError("NUL in launch options")
    return {"schema": SCHEMA, "appid": appid, **{key: value[key] for key in fields}}


def preset_path(appid: str, preset_id: str) -> pathlib.Path:
    if not re.fullmatch(r"[0-9a-f]{32}", preset_id):
        raise VaultError("Invalid preset ID")
    return home() / "presets" / game_id(appid) / (preset_id + ".json")


def write_json(path: pathlib.Path, data: dict):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp = tempfile.mkstemp(prefix=".pv-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as file:
            json.dump(data, file, ensure_ascii=False, indent=2)
            file.write("\n")
            file.flush()
            os.fsync(file.fileno())
        os.replace(temp, path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)


def profiles_for(appid: object) -> list[dict]:
    directory = home() / "presets" / game_id(appid)
    result = []
    for path in sorted(directory.glob("*.json")):
        try:
            if not re.fullmatch(r"[0-9a-f]{32}", path.stem):
                continue
            if path.stat().st_size > 100_000:
                continue
            payload = json.loads(path.read_text(encoding="utf-8"))
            item = ensure_profile(payload)
            if item["appid"] != str(appid):
                continue
            item["id"] = path.stem
            item["created_at"] = str(payload.get("created_at", ""))
            result.append(item)
        except (VaultError, OSError, ValueError):
            continue
    return sorted(result, key=lambda p: p["created_at"], reverse=True)


def get_profile(appid: object, preset_id: str) -> dict:
    match = next((p for p in profiles_for(appid) if p["id"] == preset_id), None)
    if not match:
        raise VaultError("Preset not found")
    return match


def save_profile(data: dict) -> dict:
    fields = ensure_profile({"schema": SCHEMA, **data})
    identifier = secrets.token_hex(16)
    payload = {**fields, "created_at": dt.datetime.now(dt.timezone.utc).isoformat()}
    write_json(preset_path(fields["appid"], identifier), payload)
    return {**payload, "id": identifier}


def delete_profile(appid: object, preset_id: str):
    target = preset_path(game_id(appid), preset_id)
    if not target.is_file():
        raise VaultError("Preset not found")
    target.unlink()


def import_profile(data: object, target_appid: object) -> dict:
    original = ensure_profile(data)
    target = game_id(target_appid)
    # Explicit target lets users share a preset with another game, without
    # ever copying an arbitrary local executable path.
    original["appid"] = target
    return save_profile(original)


def export_profile(appid: object, preset_id: str) -> dict:
    return ensure_profile(get_profile(appid, preset_id))


def steam_running() -> bool:
    if os.name != "posix":
        return False
    for name in ("steam_osx", "steam"):
        try:
            if subprocess.run(["pgrep", "-x", name], capture_output=True, timeout=2).returncode == 0:
                return True
        except (FileNotFoundError, subprocess.TimeoutExpired):
            pass
    return False


def write_steam(path: pathlib.Path, data: str):
    # A backup adjacent to each changed Steam file lets users recover without
    # reconstructing the file, and never overwrites a previous backup.
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    backup = path.with_name(path.name + ".protonvault-" + stamp + "-" + secrets.token_hex(3) + ".bak")
    shutil.copy2(path, backup)
    fd, temp = tempfile.mkstemp(prefix=".protonvault-", dir=path.parent)
    try:
        os.chmod(temp, path.stat().st_mode & 0o777)
        with os.fdopen(fd, "w", encoding="utf-8") as output:
            output.write(data)
            output.flush()
            os.fsync(output.fileno())
        os.replace(temp, path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
    return str(backup)


def apply_profile(appid: object, preset_id: str, user: Optional[str] = None) -> dict:
    profile = get_profile(appid, preset_id)
    if steam_running():
        raise VaultError("Close Steam completely before applying a preset. Steam can overwrite external edits.")
    path = localconfig(user)
    data = read_text(path)
    updated = replace_game_launch(data, profile["appid"], profile["launch_options"])

    files = [(path, updated)]
    if profile["compat_tool"]:
        tool_path = steam_home() / "config/config.vdf"
        if not tool_path.exists():
            raise VaultError("Steam compatibility-tool mapping file not found; no changes made")
        tool_data = read_text(tool_path)
        root = find_tool_root(tool_data, profile["appid"])
        if not root:
            raise VaultError("Compatibility-tool mapping missing for this game; no changes made")
        tool_updated = replace_scalar(tool_data, root + [profile["appid"], "name"], profile["compat_tool"])
        files.append((tool_path, tool_updated))

    # Prepare and validate every VDF change before touching either file.
    for _, contents in files:
        parse_vdf(contents)
    backups = []
    try:
        for target, new_content in files:
            if read_text(target) != new_content:
                backups.append((target, read_text(target), write_steam(target, new_content)))
    except Exception:
        for target, old_content, _ in reversed(backups):
            write_steam(target, old_content)
        raise
    return {"applied": True, "backups": [x[2] for x in backups],
            "note": "The executable filename is stored for reference; no executable path is replaced."}
