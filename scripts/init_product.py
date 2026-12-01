"""Interactive product setup. Run from a generated repository with make init."""

import fcntl
import json
import os
import re
import stat
import sys
import tempfile
from pathlib import Path

from cli_locale import translator
from release_notes import VERSION

tr = translator()

CONFIG = Path("Config/App.xcconfig")
READMES = (Path("README.md"), Path("README.zh-CN.md"))
ENVIRONMENT = Path(".codex/environments/environment.toml")
FIELDS = (
    ("APP_NAME", "Product name", "Used in the app menu and the .app filename, for example Folio.", r"[^\W_][\w .+&'’()-]*"),
    ("APP_BUNDLE_ID", "Bundle ID", "Use a reverse-domain identifier, for example com.studio.folio.", r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+"),
    ("UPDATE_REPOSITORY", "Update repository", "Enter a public GitHub owner/repo. Leave it blank to set up later, or enter - to clear it.", r"(?:[A-Za-z0-9][A-Za-z0-9-]*/(?!\.{1,2}$)[A-Za-z0-9_.-]+)?"),
    ("MARKETING_VERSION", "Version", "Use three numeric components, for example 0.1.0.", VERSION),
    ("CURRENT_PROJECT_VERSION", "Build number", "Use a positive integer and increment it for each release.", r"[1-9][0-9]*"),
)


def style(text, code):
    if sys.stdout.isatty() and "NO_COLOR" not in os.environ and os.environ.get("TERM") != "dumb":
        return f"\033[{code}m{text}\033[0m"
    return text


def ask(field, index, default):
    key, label, hint, pattern = field
    print(f"\n{style(f'{index}/{len(FIELDS)}', '36')}  {style(tr(label), '1')}\n     {tr(hint)}")
    prompt = f"     {style('›', '36')} " + (f"[{default}] " if default else "")
    while True:
        value = input(prompt).strip() or default
        if key == "UPDATE_REPOSITORY" and value == "-":
            return ""
        if re.fullmatch(pattern, value):
            return value
        print("     " + style(tr("Enter a value in the format shown above."), "33"))


def assignments(config):
    """Locate exact value spans, leaving comments and unrelated settings intact."""
    found = {}
    for key, *_ in FIELDS:
        pattern = (rf"^(?P<assignment>[ \t]*{key}[ \t]*=)(?P<spacing>[ \t]*)"
                   r"(?P<value>[^\r\n]*?)(?P<suffix>[ \t]*(?://[^\r\n]*)?)(?=\r?$)")
        matches = list(re.finditer(pattern, config, flags=re.MULTILINE))
        if len(matches) != 1:
            raise ValueError(tr("{config} must contain exactly one assignment for {key}.").format(config=CONFIG, key=key))
        found[key] = matches[0]
    return found


def replace_values(config, matches, values):
    for key, match in sorted(matches.items(), key=lambda item: item[1].start(), reverse=True):
        value = values[key]
        if value != match["value"]:
            line = match["assignment"]
            if value:
                line += (match["spacing"] or " ") + value
            if match["suffix"].strip():
                line += " " + match["suffix"] if match["suffix"].startswith("//") else match["suffix"]
            config = config[:match.start()] + line + config[match.end():]
    return config


def personalized_files(originals, old_name, settings, config):
    name = settings["APP_NAME"]
    result = {CONFIG: config}
    for readme in READMES:
        if readme not in originals:
            continue
        heading, separator, body = originals[readme].partition("\n")
        if heading.rstrip("\r") in {"# Swift macOS App Template", "# " + old_name}:
            result[readme] = "# " + name + ("\r" if heading.endswith("\r") else "") + separator + body
    if ENVIRONMENT in originals:
        # Only the environment title is managed. Actions have their own name keys.
        first_table = re.search(r"^\s*\[", originals[ENVIRONMENT], flags=re.MULTILINE)
        boundary = first_table.start() if first_table else len(originals[ENVIRONMENT])
        header = originals[ENVIRONMENT][:boundary]
        for title in ("Swift macOS App", old_name):
            current = json.dumps(title, ensure_ascii=False)
            new = json.dumps(name, ensure_ascii=False)
            header, count = re.subn(rf'^(name[ \t]*=[ \t]*){re.escape(current)}(?=[ \t]*(?:#|\r?$))',
                                    lambda m: m[1] + new, header, count=1, flags=re.MULTILINE)
            if count:
                break
        result[ENVIRONMENT] = header + originals[ENVIRONMENT][boundary:]
    return result


def write_atomic(path, text):
    mode = stat.S_IMODE(path.stat().st_mode)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        staged = Path(temp.name)
        try:
            temp.write(text.encode("utf-8"))
            temp.flush()
            os.fchmod(temp.fileno(), mode)
            os.replace(staged, path)
        finally:
            staged.unlink(missing_ok=True)


def save(root, originals, changes):
    # Lock the directory inode so replacing the config doesn't invalidate the lock.
    directory = os.open(root / CONFIG.parent, os.O_RDONLY)
    written = []
    try:
        fcntl.flock(directory, fcntl.LOCK_EX)
        for path, original in originals.items():
            if (root / path).read_bytes().decode("utf-8") != original:
                raise ValueError(tr("{path} changed during setup. Run make init again.").format(path=path))
        try:
            for path, text in changes.items():
                write_atomic(root / path, text)
                written.append(path)
        except BaseException:
            for path in reversed(written):
                write_atomic(root / path, originals[path])
            raise
    finally:
        os.close(directory)


def main(root):
    originals = {path: (root / path).read_bytes().decode("utf-8")
                 for path in (CONFIG, *READMES, ENVIRONMENT) if path == CONFIG or (root / path).is_file()}
    matches = assignments(originals[CONFIG])
    defaults = {key: match["value"] for key, match in matches.items()}
    if defaults["APP_BUNDLE_ID"] == "com.example.swift-starter":
        defaults["APP_BUNDLE_ID"] = ""
        if defaults["APP_NAME"] == "Swift Starter":
            defaults["APP_NAME"] = ""
            if root.name != "swift-macos-app-template" and re.fullmatch(FIELDS[0][3], root.name):
                defaults["APP_NAME"] = root.name

    print("\n" + style("◆  " + tr("macOS product setup"), "1;36"))
    print("   " + tr("Press Return to use the value in brackets, or Ctrl-C to cancel."))
    values = {field[0]: ask(field, index, defaults[field[0]]) for index, field in enumerate(FIELDS, 1)}
    while True:
        config = replace_values(originals[CONFIG], matches, values)
        updates = personalized_files(originals, matches["APP_NAME"]["value"], values, config)
        changes = {path: text for path, text in updates.items() if text != originals[path]}
        print("\n" + style("── " + tr("Review settings") + " ──", "1;36"))
        for index, (key, label, *_) in enumerate(FIELDS, 1):
            print(f"   {index}  {tr(label)}  {values[key] or tr('Off')}")
        if not changes:
            print("\n✓ " + tr("Settings are already up to date."))
            return
        print("\n   " + " · ".join(map(str, changes)))
        choice = input(style("   " + tr("Return to save · 1–5 to edit · n to cancel") + "  › ", "1")).strip().lower()
        if choice in ("n", "no"):
            print(tr("Canceled."))
            return
        if choice in ("", "y", "yes"):
            break
        if choice in ("1", "2", "3", "4", "5"):
            index = int(choice)
            field = FIELDS[index - 1]
            values[field[0]] = ask(field, index, values[field[0]])
    save(root, originals, changes)
    print("\n" + style("✓ " + tr("Settings saved."), "1;32") + "  " + tr("Run make setup, then make run to open the app."))


if __name__ == "__main__":
    try:
        main(Path(__file__).resolve().parents[1])
    except (EOFError, KeyboardInterrupt):
        print("\n" + tr("Canceled."), file=sys.stderr)
        sys.exit(1)
    except (OSError, ValueError) as error:
        sys.exit(str(error))
