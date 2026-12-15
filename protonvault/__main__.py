"""Run ProtonVault with python3 -m protonvault."""
import argparse
import json
import pathlib

from . import core


def main():
    parser = argparse.ArgumentParser(prog="protonvault", description="NotProton game preset vault")
    commands = parser.add_subparsers(dest="command")
    serve = commands.add_parser("serve", help="Open the local preset manager")
    serve.add_argument("--port", type=int, default=8765)
    serve.add_argument("--no-browser", action="store_true")
    commands.add_parser("doctor", help="Check Steam discovery")
    listings = commands.add_parser("list", help="List a game's presets")
    listings.add_argument("appid")
    capture = commands.add_parser("capture", help="Capture live Steam settings")
    capture.add_argument("appid")
    capture.add_argument("name")
    capture.add_argument("--steam-user")
    capture.add_argument("--exe", default="")
    export = commands.add_parser("export", help="Print portable preset JSON")
    export.add_argument("appid")
    export.add_argument("preset_id")
    imported = commands.add_parser("import", help="Import portable preset")
    imported.add_argument("appid")
    imported.add_argument("file", type=pathlib.Path)
    apply = commands.add_parser("apply", help="Apply a saved preset (Steam must be closed)")
    apply.add_argument("appid")
    apply.add_argument("preset_id")
    apply.add_argument("--steam-user")
    args = parser.parse_args()
    try:
        if args.command in (None, "serve"):
            from .server import serve as run
            run(getattr(args, "port", 8765), not getattr(args, "no_browser", False))
            return
        if args.command == "doctor":
            answer = {"steam_home": str(core.steam_home()), "users": core.users(),
                      "installed_games": len(core.game_names()),
                      "steam_running": core.steam_running()}
        elif args.command == "list":
            answer = core.profiles_for(args.appid)
        elif args.command == "capture":
            cur = core.current(args.appid, args.steam_user)
            answer = core.save_profile({**cur, "name": args.name,
                                        "game_name": core.game_names().get(args.appid, args.appid),
                                        "executable_name": args.exe})
        elif args.command == "export":
            answer = core.export_profile(args.appid, args.preset_id)
        elif args.command == "import":
            data = json.loads(args.file.read_text(encoding="utf-8"))
            answer = core.import_profile(data, args.appid)
        elif args.command == "apply":
            answer = core.apply_profile(args.appid, args.preset_id, args.steam_user)
        else:
            parser.error("Unknown command")
        print(json.dumps(answer, indent=2, ensure_ascii=False))
    except (core.VaultError, OSError, ValueError) as error:
        parser.exit(1, f"ProtonVault: {error}\n")


if __name__ == "__main__":
    main()
