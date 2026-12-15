import json
import os
import pathlib
import tempfile
import unittest
from unittest.mock import patch

from protonvault import core


LOCAL = '''"UserLocalConfigStore"
{
  "Software" {
    "Valve" {
      "Steam" {
        "apps" {
          "346110" {
            "LastPlayed" "111"
            "LaunchOptions" "WINEMSYNC=1 CX_GRAPHICS_BACKEND=dxmt %command% -windowed"
          }
        }
      }
    }
  }
}
'''
CONFIG = '''"InstallConfigStore"
{
  "Software" {
    "Valve" {
      "Steam" {
        "CompatToolMapping" {
          "346110" { "name" "CrossOver-FEX" "config" "" "priority" "250" }
        }
      }
    }
  }
}
'''


class VDFTests(unittest.TestCase):
    def test_exact_replacement_preserves_other_fields(self):
        path = core.APP_ROOT + ["346110", "LaunchOptions"]
        changed = core.replace_scalar(LOCAL, path, r'FOO="quoted" C:\Games\Odyssey %command%')
        self.assertIn('"LastPlayed" "111"', changed)
        self.assertEqual(core.scalar(changed, path), r'FOO="quoted" C:\Games\Odyssey %command%')
        self.assertEqual(core.scalar(LOCAL, path), "WINEMSYNC=1 CX_GRAPHICS_BACKEND=dxmt %command% -windowed")

    def test_insert_missing_launch_field(self):
        original = LOCAL.replace('            "LaunchOptions" "WINEMSYNC=1 CX_GRAPHICS_BACKEND=dxmt %command% -windowed"\n', '')
        path = core.APP_ROOT + ["346110", "LaunchOptions"]
        changed = core.replace_scalar(original, path, "DXMT_ENABLE_NVEXT=1 %command%", add_leaf=True)
        self.assertEqual(core.scalar(changed, path), "DXMT_ENABLE_NVEXT=1 %command%")
        self.assertEqual(core.scalar(changed, core.APP_ROOT + ["346110", "LastPlayed"]), "111")

    def test_can_add_missing_game_entry_without_losing_existing_games(self):
        new = core.replace_game_launch(LOCAL, "12345", "WINEMSYNC=1 %command%")
        self.assertEqual(core.scalar(new, core.APP_ROOT + ["12345", "LaunchOptions"]),
                         "WINEMSYNC=1 %command%")
        self.assertEqual(core.scalar(new, core.APP_ROOT + ["346110", "LastPlayed"]), "111")

    def test_bad_vdf_does_not_get_patched(self):
        with self.assertRaises(core.VaultError):
            core.parse_vdf('"root" { "missing"')
        with self.assertRaises(core.VaultError):
            core.replace_scalar('"root" { "other" "1" }', ["root", "missing"], "anything")

    def test_escaped_quotes(self):
        raw = r'"root" { "value" "C:\\Games\\Test\\game.exe \"settings\"" }'
        self.assertEqual(core.scalar(raw, ["root", "value"]), 'C:\\Games\\Test\\game.exe "settings"')


class PresetTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        base = pathlib.Path(self.temp.name)
        self.vault = base / "vault"
        self.steam = base / "Steam"
        userdata = self.steam / "userdata/12345/config"
        userdata.mkdir(parents=True)
        (userdata / "localconfig.vdf").write_text(LOCAL, encoding="utf-8")
        config = self.steam / "config"
        config.mkdir()
        (config / "config.vdf").write_text(CONFIG, encoding="utf-8")
        apps = self.steam / "steamapps"
        apps.mkdir()
        (apps / "appmanifest_346110.acf").write_text(
            '"AppState" { "appid" "346110" "name" "Assassin\'s Creed Odyssey" }',
            encoding="utf-8")
        self.env = patch.dict(os.environ, {"PROTONVAULT_HOME": str(self.vault),
                                            "PROTONVAULT_STEAM_HOME": str(self.steam)})
        self.env.start()
        self.addCleanup(self.env.stop)

    def test_capture_multiple_export_and_import(self):
        self.assertEqual(core.game_names()["346110"], "Assassin's Creed Odyssey")
        current = core.current("346110")
        self.assertIn("WINEMSYNC=1", current["launch_options"])
        self.assertEqual(current["compat_tool"], "CrossOver-FEX")
        data = {"appid": "346110", "game_name": "Odyssey", "name": "DXMT stable",
                "launch_options": current["launch_options"], "compat_tool": current["compat_tool"],
                "executable_name": "ACOdyssey.exe"}
        first = core.save_profile(data)
        another = core.save_profile({**data, "name": "Visual quality"})
        self.assertNotEqual(first["id"], another["id"])
        self.assertEqual(len(core.profiles_for("346110")), 2)
        exported = core.export_profile("346110", first["id"])
        self.assertEqual(set(exported), {"schema", "appid", "name", "game_name",
                                         "launch_options", "compat_tool", "executable_name"})
        self.assertNotIn(str(self.steam), json.dumps(exported))
        copy = core.import_profile(exported, "1234")
        self.assertEqual(copy["appid"], "1234")
        self.assertEqual(copy["executable_name"], "ACOdyssey.exe")
        core.delete_profile("346110", first["id"])
        self.assertEqual(len(core.profiles_for("346110")), 1)

    def test_apply_makes_backups_and_keeps_unrelated_vdf_data(self):
        p = core.save_profile({"appid": "346110", "game_name": "Odyssey", "name": "Custom",
              "launch_options": 'PROTON_NO_FSYNC=1 %command% -dx12',
              "compat_tool": "CrossOver-Rosetta", "executable_name": "Launcher.exe"})
        with patch.object(core, "steam_running", return_value=False):
            applied = core.apply_profile("346110", p["id"])
        self.assertEqual(len(applied["backups"]), 2)
        for backup in applied["backups"]:
            self.assertTrue(pathlib.Path(backup).exists())
        local = (self.steam / "userdata/12345/config/localconfig.vdf").read_text()
        compat = (self.steam / "config/config.vdf").read_text()
        self.assertIn('"LastPlayed" "111"', local)
        self.assertIn("PROTON_NO_FSYNC=1 %command% -dx12", local)
        self.assertEqual(core.scalar(compat, core.TOOL_ROOT + ["346110", "name"]), "CrossOver-Rosetta")
        self.assertNotIn("Launcher.exe", local)

    def test_refuse_to_modify_while_steam_runs(self):
        p = core.save_profile({"appid":"346110","game_name":"Odyssey","name":"Safe",
             "launch_options":"x=1 %command%","compat_tool":"","executable_name":""})
        with patch.object(core, "steam_running", return_value=True):
            with self.assertRaisesRegex(core.VaultError, "Close Steam"):
                core.apply_profile("346110", p["id"])

    def test_bad_filename_and_injection_rejected(self):
        with self.assertRaises(core.VaultError):
            core.save_profile({"appid":"346110","game_name":"Odyssey","name":"Unsafe",
                "launch_options":"","compat_tool":"","executable_name":"../game.exe"})

    def test_ambiguous_multiple_accounts_fail_closed(self):
        other = self.steam / "userdata/67890/config"
        other.mkdir(parents=True)
        (other / "localconfig.vdf").write_text(LOCAL)
        with self.assertRaisesRegex(core.VaultError, "Select a Steam user"):
            core.current("346110")
        self.assertEqual(core.current("346110", "12345")["appid"], "346110")


if __name__ == "__main__":
    unittest.main()
