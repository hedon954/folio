"""Extract reviewed Markdown from a Keep a Changelog version section."""
import re
import sys
from pathlib import Path

VERSION = r"[0-9]+\.[0-9]+\.[0-9]+"
HEADING = re.compile(rf"^## +\[(Unreleased|{VERSION})\](?:\([^\n]*\))?(?: +- +\d{{4}}-\d{{2}}-\d{{2}})? *$")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})")


def sections(markdown):
    result = {}
    current = None
    fence = ""
    for line in markdown.splitlines(keepends=True):
        heading = HEADING.fullmatch(line.rstrip("\r\n")) if not fence else None
        if heading:
            current = heading[1]
            if current in result:
                raise ValueError(f"CHANGELOG.md has duplicate section [{current}]")
            result[current] = []
            continue
        if not fence and re.match(r"^##\s+\[", line):
            raise ValueError(f"Invalid CHANGELOG.md version heading: {line.strip()}")
        if current is not None:
            result[current].append(line)
        marker = FENCE.match(line)
        if marker:
            if not fence:
                fence = marker[1]
            elif marker[1][0] == fence[0] and len(marker[1]) >= len(fence) and line.strip() == marker[1]:
                fence = ""
    return result


def release_body(markdown, tag):
    if not re.fullmatch("v" + VERSION, tag):
        raise ValueError("Expected RELEASE_TAG=vMAJOR.MINOR.PATCH")
    blocks = sections(markdown)
    if tag[1:] not in blocks:
        raise ValueError(f"CHANGELOG.md is missing [{tag[1:]}]")
    body = "".join(blocks[tag[1:]]).strip("\r\n")
    # A separator before the next release is part of the changelog layout.
    body = re.sub(r"(?:^|\n)---[ \t]*\Z", "", body).rstrip("\r\n")
    prose = re.sub(r"<!--.*?-->", "", body, flags=re.S)
    prose = re.sub(r"^[ \t]*#{1,6} .*$", "", prose, flags=re.M)
    if not prose.strip():
        raise ValueError(f"CHANGELOG.md [{tag[1:]}] has no release notes")
    return body + "\n"


if __name__ == "__main__":
    try:
        text = release_body(Path("CHANGELOG.md").read_text(encoding="utf-8"), sys.argv[1])
        output = Path("build/release-notes.md")
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(text, encoding="utf-8")
        print(output)
    except (IndexError, ValueError, OSError) as error:
        sys.exit(str(error))
