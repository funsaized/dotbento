"""Exercise settings merging against real temporary files."""

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

SPEC = importlib.util.spec_from_file_location(
    "configure_pi", Path(__file__).with_name("configure-pi.py")
)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
DEFAULTS = Path(__file__).resolve().parents[1] / "pi" / "settings.json"


class ConfigurePiTests(unittest.TestCase):
    def test_merge_preserves_local_settings_and_is_idempotent(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "settings.json"
            original = {
                "theme": "local-theme",
                "deviceId": "local-id",
                "packages": ["git:example.com/local/package"],
                "defaultProvider": "anthropic",
                "enabledModels": ["anthropic/*"],
                "modelThinkingLevels": {"anthropic/local": "high"},
            }
            destination.write_text(json.dumps(original))
            MODULE.configure(DEFAULTS, destination, "first")
            merged = json.loads(destination.read_text())
            for key in ("theme", "deviceId", "packages"):
                self.assertEqual(merged[key], original[key])
            self.assertEqual(merged["defaultProvider"], "openai")
            self.assertEqual(merged["defaultTools"], ["+codemode"])
            self.assertEqual(merged["modelThinkingLevels"]["anthropic/local"], "high")
            self.assertEqual(merged["modelThinkingLevels"]["openai/gpt-6.2-sol"], "low")
            self.assertEqual(merged["modelThinkingLevels"]["openai/gpt-6.2-astra"], "medium")
            self.assertEqual(merged["modelThinkingLevels"]["deepseek/deepseek-flash"], "max")
            self.assertIn("openai/gpt-6.2-astra:medium", merged["enabledModels"])
            self.assertIn("deepseek/deepseek-flash:max", merged["enabledModels"])
            self.assertIn("openai-codex/gpt-6.3-astra:medium", merged["enabledModels"])
            self.assertEqual(len(merged["enabledModels"]), 5)
            backup = destination.with_name("settings.json.bak-first")
            self.assertEqual(json.loads(backup.read_text()), original)
            MODULE.configure(DEFAULTS, destination, "second")
            self.assertFalse(destination.with_name("settings.json.bak-second").exists())

    def test_models_merge_by_id_and_preserve_local_options(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "models.json"
            models = [{"id": "local"}, {"id": "gpt-6.3-astra", "maxTokens": 1, "cost": {"input": 2}}]
            destination.write_text(json.dumps({"providers": {"openai-codex": {"models": models}}}))
            for stamp in ("first", "second"):
                MODULE.configure(DEFAULTS.with_name("models.json"), destination, stamp)
            merged = json.loads(destination.read_text())["providers"]["openai-codex"]["models"]
            self.assertEqual(len(merged), 2)
            self.assertEqual(merged[0], models[0])
            self.assertEqual(merged[1]["cost"], models[1]["cost"])
            self.assertEqual(merged[1]["maxTokens"], 128000)
            self.assertFalse(destination.with_name("models.json.bak-second").exists())

    def test_dry_run_leaves_existing_and_missing_settings_untouched(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "settings.json"
            MODULE.configure(DEFAULTS, destination, "dry", True)
            self.assertFalse(destination.exists())
            destination.write_text('{"theme":"local"}')
            MODULE.configure(DEFAULTS, destination, "dry", True)
            self.assertEqual(destination.read_text(), '{"theme":"local"}')
            self.assertEqual(list(Path(directory).iterdir()), [destination])

    def test_web_defaults_preserve_private_credentials_and_nested_preferences(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "web-search.json"
            original = {
                "tavilyApiKey": "test-only-placeholder",
                "provider": "exa",
                "fetchRouting": {"providers": ["jina"], "localPreference": True},
            }
            destination.write_text(json.dumps(original))
            MODULE.configure(DEFAULTS.with_name("web-search.json"), destination, "web")
            merged = json.loads(destination.read_text())
            self.assertEqual(merged["tavilyApiKey"], original["tavilyApiKey"])
            self.assertEqual(merged["provider"], "tavily")
            self.assertEqual(merged["webSearch"]["allowedProviders"], ["tavily"])
            self.assertEqual(merged["fetchRouting"]["providers"], ["http"])
            self.assertTrue(merged["fetchRouting"]["localPreference"])
            self.assertEqual(destination.stat().st_mode & 0o777, 0o600)
            backup = destination.with_name("web-search.json.bak-web")
            self.assertEqual(backup.stat().st_mode & 0o777, 0o600)
            self.assertEqual(json.loads(backup.read_text()), original)

    def test_new_settings_and_invalid_existing_file(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "agent" / "settings.json"
            MODULE.configure(DEFAULTS, destination, "new")
            self.assertEqual(json.loads(destination.read_text()), json.loads(DEFAULTS.read_text()))
            destination.write_text("not json")
            with self.assertRaises(json.JSONDecodeError):
                MODULE.configure(DEFAULTS, destination, "invalid")
            self.assertEqual(destination.read_text(), "not json")
            self.assertFalse(destination.with_name("settings.json.bak-invalid").exists())

    def test_omarchy_disables_only_addon_search(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "web-search.json"
            destination.write_text(json.dumps({
                "tavilyApiKey": "test-only-placeholder",
                "tools": {"webSearch": {"enabled": True}, "fetchContent": {"enabled": True}},
            }))
            MODULE.configure(
                DEFAULTS.with_name("web-search.json"), destination, "omarchy",
                disable_web_access_search=True,
            )
            merged = json.loads(destination.read_text())
            self.assertFalse(merged["tools"]["webSearch"]["enabled"])
            self.assertTrue(merged["tools"]["fetchContent"]["enabled"])
            self.assertEqual(merged["tavilyApiKey"], "test-only-placeholder")

    def test_pinata_migrates_web_provider_without_editing_symlink_target(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            bundled_search, web_access = root / "web-search.ts", root / "index.ts"
            local = root / "local-pinata.json"
            original = {
                "backend": "process",
                "webExtension": str(web_access),
                "toolProviders": {"local": {"extension": "local.ts", "tools": ["local_tool"]}},
            }
            local.write_text(json.dumps(original))
            destination = root / "pinata.json"
            destination.symlink_to(local)
            for stamp in ("first", "second"):
                MODULE.configure(
                    DEFAULTS.with_name("pinata.json"), destination, stamp,
                    pinata_web_providers=(bundled_search, web_access),
                )
            self.assertFalse(destination.is_symlink())
            self.assertEqual(json.loads(local.read_text()), original)
            merged = json.loads(destination.read_text())
            self.assertNotIn("webExtension", merged)
            self.assertEqual(merged["backend"], original["backend"])
            providers = merged["toolProviders"]
            self.assertEqual(providers["local"], original["toolProviders"]["local"])
            self.assertEqual(providers["omarchy-web-search"], {
                "extension": str(bundled_search), "tools": ["web_search"],
            })
            self.assertEqual(providers["pi-web-access"], {
                "extension": str(web_access),
                "tools": ["web_enable", "fetch_content", "get_search_content"],
            })
            self.assertFalse(destination.with_name("pinata.json.bak-second").exists())


if __name__ == "__main__":
    unittest.main()
