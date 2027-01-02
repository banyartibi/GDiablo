#!/usr/bin/env python3
"""The game's version: one number in the file VERSION, the same for the phone, Linux and Windows.

Every change of the game is at least one patch version (owner, 2026-12-27), and a version that is out is never built again:
whoever has 0.1.3 has the same game as everybody else with 0.1.3. The main menu shows it, from application/config/version in
godot_d1_3d/project.godot: `bump` writes both, and `for-build` stops when they differ. Standard library only.

A public version has three numbers (0.7.1). Work that is not (yet) a public release is internal and carries a fourth
number (0.7.1.1, then 0.7.1.2, ...): internal builds stay in the private repo until the owner explicitly calls a public
release ready, and everything accumulated internally then ships together as the next three-number version. `bump internal`
grows the fourth number; a patch/minor/major bump drops it, as a public version supersedes its internal predecessors.

    python3 tools/version.py                      # 0.1.0
    python3 tools/version.py code                 # 10000: Android's number, which must grow with every version
    python3 tools/version.py bump [patch|minor|major|internal]
    python3 tools/version.py for-build            # as the first; stops when that version is out and this is another commit
    python3 tools/version.py --self-test
"""
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FILE = REPO / "VERSION"
PROJECT = REPO / "godot_d1_3d" / "project.godot"


def parse(text: str) -> tuple[int, int, int, int]:
    """(major, minor, patch, internal); the internal component is 0 in a public three-number version.

    Minor, patch and internal end at 99, so that code() has a slot for every one of them."""
    number = r"(0|[1-9]\d?)"
    found = re.fullmatch(rf"(0|[1-9]\d*)\.{number}\.{number}(?:\.{number})?", text.strip())
    if not found:
        raise ValueError(f"not a version: {text.strip()!r}")
    parts = [int(g) if g is not None else 0 for g in found.groups()]
    return parts[0], parts[1], parts[2], parts[3]


def render(parts: tuple[int, int, int, int]) -> str:
    """The version as written: without the internal component when it is 0 (the public form)."""
    major, minor, patch, internal = parts
    text = f"{major}.{minor}.{patch}"
    return f"{text}.{internal}" if internal else text


def bump(version: str, part: str) -> str:
    major, minor, patch, internal = parse(version)
    after = {
        "patch": (major, minor, patch + 1, 0),
        "minor": (major, minor + 1, 0, 0),
        "major": (major + 1, 0, 0, 0),
        "internal": (major, minor, patch, internal + 1),
    }
    if part not in after:
        raise ValueError(f"no such part: {part!r} (patch|minor|major|internal)")
    return render(after[part])


def code(version: str) -> int:
    # One hundred slots per patch number: 0.7.1 < 0.7.1.1 < 0.7.1.2 < ... < 0.7.1.99 < 0.7.2. Every
    # code under this formula is also above every code the old three-number formula ever issued
    # for an earlier version, so numbers stay monotonic across the scheme change.
    major, minor, patch, internal = parse(version)
    return (major * 10000 + minor * 100 + patch) * 100 + internal


def in_project(settings: str, version: str) -> str:
    """The text of project.godot with this version in it."""
    after, found = re.subn(r'^config/version=".*"$', f'config/version="{version}"', settings, flags=re.M)
    if found != 1:
        raise ValueError(f"project.godot: {found} lines config/version, not one")
    return after


def refusal(version: str, tag_commit: str, head: str) -> str:
    """Why this version must not be built from `head`; "" when it may. `tag_commit`: the commit it is out from, or ""."""
    if tag_commit in ("", head):
        return ""
    return f"{version} is out already, from {tag_commit[:7]}. A change needs a new version: python3 tools/version.py bump"


def _raises(text: str) -> bool:
    try:
        parse(text)
    except ValueError:
        return True
    return False


def _raises_in_project(settings: str) -> bool:
    try:
        in_project(settings, "0.1.0")
    except ValueError:
        return True
    return False


def self_test() -> int:
    checks = {
        "a version is three numbers": parse("0.1.0\n") == (0, 1, 0, 0) and parse("12.34.56") == (12, 34, 56, 0),
        "an internal version is four numbers": parse("0.7.1.1") == (0, 7, 1, 1) and parse("0.7.1.12") == (0, 7, 1, 12),
        "nothing else is one": all(_raises(t) for t in ("", "0.1", "0.1.0.1.1", "0.1.0.100", "0.1.0.01", "v0.1.0", "0.1.x", "0.1.-1", "0.01.0", "0.1.100", "0.100.0")),
        "a patch": bump("0.1.0", "patch") == "0.1.1" and bump("0.1.9", "patch") == "0.1.10",
        "a minor version starts its patches afresh": bump("0.1.7", "minor") == "0.2.0",
        "a major one both": bump("0.9.7", "major") == "1.0.0",
        "an internal one grows the fourth number": bump("0.7.1", "internal") == "0.7.1.1" and bump("0.7.1.1", "internal") == "0.7.1.2" and bump("0.7.1.9", "internal") == "0.7.1.10",
        "a public bump drops the internal number": bump("0.7.1.2", "patch") == "0.7.2" and bump("0.7.1.2", "minor") == "0.8.0" and bump("0.7.1.2", "major") == "1.0.0",
        "the public form has no fourth number": render(parse("0.7.1")) == "0.7.1" and render(parse("0.7.1.0")) == "0.7.1" and render(parse("0.7.1.3")) == "0.7.1.3",
        "Android's number": code("0.1.0") == 10000 and code("1.2.3") == 1020300,
        "it grows": code("0.1.99") < code("0.2.0") < code("0.99.99") < code("1.0.0"),
        "internal numbers grow inside their patch": code("0.7.1") < code("0.7.1.1") < code("0.7.1.2") < code("0.7.1.99") < code("0.7.2"),
        "a new version may be built": refusal("0.1.0", "", "abc") == "",
        "one that is out, from its own commit too": refusal("0.1.0", "abc", "abc") == "",
        "but not from another": "bump" in refusal("0.1.0", "abc", "def"),
        "the file VERSION is one": code(FILE.read_text()) > 0,
        "the game's own number is written into its project": in_project('a="1"\nconfig/version="0.1.0"\nb="2"\n', "0.1.1") == 'a="1"\nconfig/version="0.1.1"\nb="2"\n',
        "a project without a number is a fault": _raises_in_project('a="1"\n'),
        "the project has the same version as VERSION": in_project(PROJECT.read_text(), FILE.read_text().strip()) == PROJECT.read_text(),
    }
    for name, good in checks.items():
        if not good:
            print("FAIL self-test:", name)
    if all(checks.values()):
        print(f"OK   self-test: {len(checks)} checks")
    return 0 if all(checks.values()) else 1


def _git(*args: str) -> str:
    return subprocess.run(["git", "-C", str(REPO), *args], capture_output=True, text=True).stdout.strip()


def main() -> int:
    args = sys.argv[1:] or ["show"]
    if args == ["--self-test"]:
        return self_test()
    version = render(parse(FILE.read_text()))
    if args[0] == "bump":
        version = bump(version, args[1] if len(args) > 1 else "patch")
        settings = in_project(PROJECT.read_text(), version)
        FILE.write_text(version + "\n")
        PROJECT.write_text(settings)
    elif args[0] == "code":
        print(code(version))
        return 0
    elif args[0] == "for-build":
        why = refusal(version, _git("rev-list", "-n", "1", f"v{version}", "--"), _git("rev-parse", "HEAD"))
        if not why and in_project(PROJECT.read_text(), version) != PROJECT.read_text():
            why = f"godot_d1_3d/project.godot does not say {version} as VERSION does: python3 tools/version.py bump writes both"
        if why:
            print(why, file=sys.stderr)
            return 1
    elif args[0] != "show":
        print(__doc__, file=sys.stderr)
        return 2
    print(version)
    return 0


if __name__ == "__main__":
    sys.exit(main())
