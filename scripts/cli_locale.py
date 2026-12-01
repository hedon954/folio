"""Use the terminal's message locale or the macOS preferred language list."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path


def preferred_languages():
    override = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES")
    if override:
        return [override]
    if sys.platform == "darwin":
        result = subprocess.run(["/usr/bin/defaults", "read", "-g", "AppleLanguages"],
                                capture_output=True, text=True)
        if result.returncode == 0:
            return re.findall(r"[A-Za-z]+(?:[-_][A-Za-z0-9]+)*", result.stdout)
    return [os.environ.get("LANG", "en")]


def translator(languages=None):
    if languages is None:
        languages = preferred_languages()
    for tag in languages:
        parts = re.split(r"[-_]", re.split(r"[.@]", tag.lower(), maxsplit=1)[0])
        language = parts[0]
        if language == "zh":
            traditional = "hant" in parts or ("hans" not in parts and any(region in parts for region in ("tw", "hk", "mo")))
            filename = "cli.zh-Hant.json" if traditional else "cli.zh-Hans.json"
            messages = json.loads((Path(__file__).with_name("locales") / filename).read_text(encoding="utf-8"))
            return lambda message: messages.get(message, message)
        if language == "en":
            break
    return lambda message: message


COMMANDS = (
    ("upgrade", "Build arm64 Release and update /Applications (INSTALL_DIR overrides)"),
    ("init", "Personalize this checkout with the interactive product wizard"),
    ("setup", "Install development tools and hooks, generate the Xcode project"),
    ("build / run", "Build arm64 Debug / launch this checkout"),
    ("test", "Run arm64 unit tests (optional TEST_FILTER=SwiftAppTests/...)"),
    ("format", "Apply SwiftFormat"),
    ("check", "Run script tests and check tools, formatting and lint"),
    ("verify", "Run check, build and tests"),
    ("dmg", "Package and check a Universal 2 release image"),
    ("release", "Verify this revision and build the release DMG"),
    ("release-notes", "Extract reviewed changelog Markdown (RELEASE_TAG=vX.Y.Z)"),
    ("env / generate / format-check / lint / clean", ""),
)


if __name__ == "__main__":
    tr = translator()
    if sys.argv[1:] == ["--help"]:
        for name, description in COMMANDS:
            print(f"{name:<15} {tr(description)}".rstrip())
    else:
        print(tr(sys.argv[1]).format(*sys.argv[2:]))
