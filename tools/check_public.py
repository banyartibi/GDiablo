#!/usr/bin/env python3
"""Looks through the files that would go to the public repository: no game data, no engine picture or map that DevilutionX
does not ship itself, no font without its licence, no home folder, no key, no mail address of ours.

    tools/check_public.py <folder>      # exit 1 = something must not go out
    tools/check_public.py --self-test
"""
import re
import sys
import tempfile
from pathlib import Path

NEVER = re.compile(r"\.(mpq|hsv|sv|keystore|jks|pem|p12|apk|so|dll|exe|pck)$", re.I)
ENGINE = re.compile(r"\.(clx|cel|cl2|pcx|smk|dun|til|min|sol|amp)$", re.I)      # only DevilutionX's own, byte for byte
SHIPPED = "DevilutionX/Packaging/resources/assets/"
TEXT = {
    "a home folder": re.compile(rb"/home/(?!a/|somebody/|user/)[a-z][\w-]*/"),
    "a key": re.compile(rb"gh[pousr]_[A-Za-z0-9]{30}|github_pat_\w{30}|sk-ant-[\w-]{20}|AKIA[0-9A-Z]{16}|AIza[\w-]{35}|-----BEGIN [A-Z ]*PRIVATE KEY"),
    "a mail address": re.compile(rb"[\w.+-]+@gmail\.com"),
}
BIG = 50_000_000


def problems(root: Path) -> list[str]:
    files = {str(p.relative_to(root)): p for p in sorted(root.rglob("*")) if p.is_file()}
    shipped = {n.removeprefix(SHIPPED): p for n, p in files.items() if n.startswith(SHIPPED)}
    licences = (root / "assets/LICENSES.txt").read_text() if "assets/LICENSES.txt" in files else ""
    bad = []
    for name, path in files.items():
        own = not name.startswith("DevilutionX/")
        data = path.read_bytes()
        if own and NEVER.search(name):
            bad.append(f"{name}: game data, a program or a key file")
        original = shipped.get(name.removeprefix("assets/"))
        if own and ENGINE.search(name) and (original is None or original.read_bytes() != data):
            bad.append(f"{name}: not a file that DevilutionX ships itself")
        if re.search(r"\.(ttf|otf|woff2?)$", name) and path.name not in licences:
            bad.append(f"{name}: a font that assets/LICENSES.txt does not name")
        if len(data) > BIG:
            bad.append(f"{name}: {len(data) // 1_000_000} MB")
        if b"\0" not in data[:4000]:
            bad += [f"{name}: {what}: {m.group()[:60].decode('latin1')}" for what, r in TEXT.items() if own and (m := r.search(data))]
    return bad


def self_test() -> int:
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)

        def put(name: str, data: bytes = b"x") -> None:
            (root / name).parent.mkdir(parents=True, exist_ok=True)
            (root / name).write_bytes(data)
        put("assets/LICENSES.txt", b"Good.ttf: OFL")
        put("assets/fonts/Good.ttf")
        put("README.md", b"~/.local/share, /home/user/x, /home/somebody/")
        put(SHIPPED + "data/box.clx")
        put("assets/data/box.clx")
        put(SHIPPED + "data/bar.clx")
        clean = problems(root)
        wrong = {"a.mpq": b"x", "assets/levels/l1s.clx": b"x", "assets/data/bar.clx": b"another picture", "assets/fonts/Paid.ttf": b"x", "a.sh": b"cd /home/" + b"anna/x", "assets/levels/l1.dun": b"x",
                 "b.txt": b"ghp_" + b"a" * 36, "c.md": b"me" + b"@gmail.com"}
        for name, data in wrong.items():
            put(name, data)
        found = {p.split(":")[0] for p in problems(root)}
    ok = clean == [] and found == set(wrong)
    print("OK   self-test" if ok else f"FAIL self-test: clean {clean}, found {sorted(found)}")
    return 0 if ok else 1


def main() -> int:
    if sys.argv[1:] == ["--self-test"]:
        return self_test()
    bad = problems(Path(sys.argv[1]))
    for line in bad:
        print("FAIL", line)
    print(f"{'FAIL' if bad else 'OK  '} public files: {len(bad)} problems")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
