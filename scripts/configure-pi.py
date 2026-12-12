#!/usr/bin/env python3
"""Merge portable Pi preferences without replacing machine-local settings."""

import argparse
import json
import os
import tempfile
from pathlib import Path


def merge_defaults(current: dict, defaults: dict) -> dict:
    merged = dict(current)
    for key, value in defaults.items():
        if isinstance(value, dict) and isinstance(current.get(key), dict):
            merged[key] = merge_defaults(current[key], value)
        elif key == "models" and isinstance(value, list) and isinstance(current.get(key), list):
            models = {model["id"]: model for model in current[key]}
            for model in value:
                model_id = model["id"]
                models[model_id] = merge_defaults(models.get(model_id, {}), model)
            merged[key] = list(models.values())
        else:
            merged[key] = value
    return merged


def migrate_pinata_web(settings: dict, bundled_search: Path, web_access: Path) -> None:
    legacy = settings.get("webExtension")
    if not isinstance(legacy, str) or Path(legacy).expanduser().resolve() != web_access.resolve():
        return

    providers = dict(settings.get("toolProviders", {}))
    for name, extension, tools in (
        ("omarchy-web-search", bundled_search, ["web_search"]),
        ("pi-web-access", web_access, ["web_enable", "fetch_content", "get_search_content"]),
    ):
        provider = {"extension": str(extension), "tools": tools}
        if name in providers and providers[name] != provider:
            raise ValueError(f"Existing Piñata tool provider would be replaced: {name}")
        providers[name] = provider
    settings.pop("webExtension")
    settings["toolProviders"] = providers


def configure(
    source: Path,
    destination: Path,
    stamp: str,
    dry_run: bool = False,
    *,
    disable_web_access_search: bool = False,
    pinata_web_providers: tuple[Path, Path] | None = None,
) -> None:
    defaults = json.loads(source.read_text())
    current = json.loads(destination.read_text()) if destination.exists() else {}
    if not isinstance(defaults, dict) or not isinstance(current, dict):
        raise ValueError("Pi settings must be JSON objects")
    merged = merge_defaults(current, defaults)
    if disable_web_access_search:
        merged = merge_defaults(merged, {"tools": {"webSearch": {"enabled": False}}})
    if pinata_web_providers:
        migrate_pinata_web(merged, *pinata_web_providers)
    if merged == current and destination.is_file() and not destination.is_symlink():
        if not dry_run:
            destination.chmod(0o600)
        print(f"  Pi settings already current: {destination}")
        return
    if dry_run:
        print(f"  would merge {source} into {destination} (backing up existing settings)")
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        backup = destination.with_name(f"{destination.name}.bak-{stamp}")
        contents = destination.read_bytes()
        fd = os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as file:
            file.write(contents)
        print(f"  backed up {destination} to {backup}")
    # Replace atomically, including when an earlier install linked the config.
    with tempfile.NamedTemporaryFile(mode="w", dir=destination.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            file.write(json.dumps(merged, indent=2) + "\n")
            file.close()
            temporary.replace(destination)
        finally:
            temporary.unlink(missing_ok=True)
    print(f"  merged Pi settings: {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("stamp")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--disable-web-access-search", action="store_true")
    parser.add_argument("--pinata-web-providers", nargs=2, type=Path, metavar=("SEARCH", "FETCH"))
    args = parser.parse_args()
    try:
        configure(
            args.source,
            args.destination,
            args.stamp,
            args.dry_run,
            disable_web_access_search=args.disable_web_access_search,
            pinata_web_providers=args.pinata_web_providers,
        )
    except (OSError, ValueError) as error:
        parser.exit(1, f"Pi configuration failed: {error}\n")
