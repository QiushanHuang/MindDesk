#!/usr/bin/env python3
"""Offline checks for the bilingual GitHub landing page. No package installs."""
from io import BytesIO
from pathlib import Path
import re
import struct
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
VERSION = "v" + (ROOT / "VERSION").read_text().strip()
RELEASES = "https://github.com/QiushanHuang/MindDesk/releases"


def require(condition, message):
    if not condition:
        raise SystemExit(f"README: {message}")


def check_tour(stem):
    """Walk GIF block boundaries so compressed pixels cannot be counted as frames."""
    data = (ROOT / f"{stem}.gif").read_bytes()
    poster = (ROOT / f"{stem}.png").read_bytes()
    stream = BytesIO(data)

    def read(count):
        chunk = stream.read(count)
        require(len(chunk) == count, f"truncated {stem}.gif")
        return chunk

    def palette(flags):
        if flags & 0x80:
            read(6 << (flags & 7))

    def blocks():
        while True:
            size = read(1)[0]
            if not size:
                break
            yield read(size)

    require(read(6) == b"GIF89a", f"bad GIF header in {stem}")
    width, height, flags = struct.unpack("<HHBxx", read(7))
    require((width, height) == (1600, 352), f"unexpected dimensions for {stem}")
    require(poster.startswith(b"\x89PNG\r\n\x1a\n") and poster[16:24] == struct.pack(">II", width, height),
            f"missing or mismatched poster for {stem}")
    palette(flags)
    delays, loop, delay = [], False, None
    while True:
        kind = read(1)
        if kind == b";":
            break
        if kind == b"!":
            label = read(1)
            extension = list(blocks())
            if label == b"\xff" and extension == [b"NETSCAPE2.0", b"\x01\x00\x00"]:
                loop = True
            if label == b"\xf9":
                require(len(extension) == 1 and len(extension[0]) == 4, f"bad frame control for {stem}")
                delay = int.from_bytes(extension[0][1:3], "little")
        elif kind == b",":
            palette(read(9)[-1])
            read(1)  # LZW minimum code size
            require(sum(map(len, blocks())) > 0, f"empty frame in {stem}")
            delays.append(delay)
            delay = None
        else:
            raise SystemExit(f"README: bad GIF block in {stem}")
    require(loop and delays == [4] * 320, f"expected an infinite 320-frame loop at 25 fps in {stem}")


def check_link(link):
    target = urlsplit(link)
    if target.scheme == "https":
        return
    path = (ROOT / unquote(target.path or "README.md")).resolve()
    require(ROOT in path.parents and path.exists(), f"missing local target {link}")
    if target.fragment:
        text = path.read_text(encoding="utf-8")
        anchors = set(re.findall(r'<a [^>]*(?:name|id)="([^"]+)"', text))
        for heading in re.findall(r"^#+ (.+)$", text, re.MULTILINE):
            anchors.add(re.sub(r"[^\w -]", "", heading.lower()).replace(" ", "-"))
        require(unquote(target.fragment) in anchors, f"missing anchor {link}")


readme = (ROOT / "README.md").read_text(encoding="utf-8")
for link in re.findall(r'(?:href|src|srcset)="([^"]+)"', readme) + re.findall(r"\]\(([^)\s]+)\)", readme):
    check_link(link)
require(all(re.search(r'\balt="[^"]+"', img) for img in re.findall(r"<img [^>]+>", readme)),
        "all images need alternate text")
en, delimiter, zh = readme.partition('<a id="中文"')
require(delimiter and '<a id="english"' in en, "keep English above Chinese")
for lang, section in [("en", en), ("zh", zh)]:
    stem = f"docs/brand/workspace-tour-{lang}"
    wanted = {
        "#english", "#中文", f"{RELEASES}/tag/{VERSION}", f"{stem}.png",
        f"docs/releases/{VERSION}.md" + ("#中文更新说明" if lang == "zh" else ""),
        f"docs/user-manual.md" + ("#中文操作指南" if lang == "zh" else ""),
        f"{RELEASES}/download/{VERSION}/SHA256SUMS.txt",
        *(f"{RELEASES}/download/{VERSION}/MindDesk-{VERSION}-macOS-arm64-adhoc.{ext}" for ext in ("dmg", "zip")),
    }
    badges = set(re.findall(r'<a href="([^"]+)">\s*<img src="docs/brand/badges/', section))
    require(not wanted - badges, f"missing {lang} badges: {sorted(wanted - badges)}")
    require(f'src="{stem}.gif"' in section and
            f'media="(prefers-reduced-motion: reduce)" srcset="{stem}.png"' in section,
            f"missing {lang} animation or reduced-motion source")
    check_tour(stem)
print(f"README links, downloads, images and GIF timing OK for {VERSION}")
