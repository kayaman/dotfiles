#!/usr/bin/env python3
"""Configure GNOME app switching for keyd's tap bindings."""
import argparse
import ast
import os
from pathlib import Path
import subprocess
import sys

APPS = (("com.mitchellh.ghostty.desktop", "<Super><Alt>F9"), ("google-chrome.desktop", "<Super><Alt>F4"))
SHELL = "org.gnome.shell"
KEYS = "org.gnome.shell.keybindings"


def get_list(schema, key):
    value = subprocess.check_output(["gsettings", "get", schema, key], text=True).strip()
    return [] if value == "@as []" else ast.literal_eval(value)


def set_list(schema, key, value):
    subprocess.run(["gsettings", "set", schema, key, repr(value)], check=True)


def favorite_order(favorites):
    result = list(favorites)
    app_ids = [app for app, _ in APPS]
    for app in app_ids:
        if app not in result:
            result.append(app)
        index = result.index(app)
        if index >= 9:
            position = next(i for i in range(8, -1, -1) if result[i] not in app_ids)
            result[position], result[index] = result[index], result[position]
    return result


def desktop_exists(app):
    roots = [os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))]
    roots += os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    return any((Path(root) / "applications" / app).is_file() for root in roots)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for app, _ in APPS:
        if not desktop_exists(app):
            print(f"Desktop application not found: {app}", file=sys.stderr)
            return 1
    favorites = get_list(SHELL, "favorite-apps")
    ordered = favorite_order(favorites)
    slots = {ordered.index(app) + 1: key for app, key in APPS}
    changes = []
    for index in range(1, 10):
        name = f"switch-to-application-{index}"
        current = get_list(KEYS, name)
        desired = [binding for binding in current if binding not in ("F13", "F14", "<Super><Alt>F9", "<Super><Alt>F4")]
        if index in slots:
            desired.append(slots[index])
        if desired != current:
            changes.append((name, desired))
    if args.check:
        return int(favorites != ordered or bool(changes))
    if favorites != ordered:
        set_list(SHELL, "favorite-apps", ordered)
    for name, desired in changes:
        set_list(KEYS, name, desired)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, SyntaxError, subprocess.CalledProcessError) as error:
        print(f"GNOME app focus configuration failed: {error}", file=sys.stderr)
        sys.exit(1)
