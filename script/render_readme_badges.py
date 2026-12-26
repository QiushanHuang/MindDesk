#!/usr/bin/env python3
"""Render the small, self-contained SVG links in the GitHub README."""
from pathlib import Path
from xml.sax.saxutils import escape
import argparse


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/brand/badges"
VERSION = (ROOT / "VERSION").read_text().strip()

# Icons use the same 16 point grid. Fixed widths leave room for font substitution.
ICONS = {
    "globe": 'M15 8a7 7 0 1 1-14 0 7 7 0 1 1 14 0M1 8h14M8 1C4 4 4 12 8 15 12 12 12 4 8 1Z',
    "tag": 'M1.5 2h6l7 7-5.5 5.5-7.5-7ZM5 5h.2',
    "mac": 'M2 2.5h12v8H2zM1 13.5h14',
    "license": 'M4 1h6l3 3v11H4zM10 1v4h3M6 8h5M6 11h4',
    "download": 'M8 1v9m-4-4 4 4 4-4M2 10v4h12v-4',
    "check": 'M8 1 2 3v5q0 4 6 7 6-3 6-7V3ZM5 8l2 2 4-4',
    "book": 'M8 4Q5 2 1 3v10q4-1 7 1 3-2 7-1V3q-4-1-7 1v10',
    "image": 'M1 2h14v12H1zM1 12l4-4 3 3 3-4 4 5M5 5.5h.3',
    "notes": 'M3 1.5h10v13H3zM6 5h4M6 8h4M6 11h2',
    "clock": 'M1 3v4h4M1 7a7 7 0 1 1 1 5M8 4v4l3 2',
    "chart": 'M2 2v12h13M5 10V8m4 2V5m4 5V2',
    "issue": 'M1 2h14v10H7l-4 3v-3H1zM5 7h.2M8 7h.2M11 7h.2',
    "up": 'M8 14V2M3 7l5-5 5 5',
}
BADGES = [
    # name, label, glyph, width, treatment
    ("english", "English", "globe", 93, "ink"),
    ("chinese", "简体中文", "globe", 97, "ink"),
    ("release", f"v{VERSION}", "tag", 86, "mint"),
    ("platform", "macOS 14+ · Apple silicon", "mac", 204, "soft"),
    ("license", "MIT", "license", 66, "soft"),
    ("dmg", "Download DMG", "download", 158, "primary"),
    ("dmg-zh", "下载 DMG", "download", 122, "primary"),
    ("zip", "ZIP", "download", 70, "secondary"),
    ("sha256", "SHA-256", "check", 108, "secondary"),
    ("notes", "Release notes", "notes", 140, "secondary"),
    ("notes-zh", "更新说明", "notes", 104, "secondary"),
    ("guide", "Guide", "book", 86, "secondary"),
    ("guide-zh", "使用指南", "book", 104, "secondary"),
    ("still", "Still image", "image", 115, "secondary"),
    ("still-zh", "静态图", "image", 92, "secondary"),
    ("screenshots", "Screenshots", "image", 125, "soft"),
    ("screenshots-zh", "界面截图", "image", 98, "soft"),
    ("measurements", "Benchmarks", "chart", 124, "soft"),
    ("measurements-zh", "性能实测", "chart", 98, "soft"),
    ("history", "Changelog", "clock", 112, "soft"),
    ("history-zh", "更新记录", "clock", 98, "soft"),
    ("issues", "Report an issue", "issue", 145, "soft"),
    ("issues-zh", "反馈问题", "issue", 98, "soft"),
    ("top", "Back to top", "up", 115, "mint"),
    ("top-zh", "返回顶部", "up", 98, "mint"),
]
STYLES = {
    "primary": ("#08766e", "#ffffff", 36),
    "secondary": ("#163652", "#ffffff", 36),
    "ink": ("#132d46", "#ffffff", 28),
    "mint": ("#bdf1e5", "#0b514c", 28),
    "soft": ("#e7eff5", "#173852", 28),
}


def render(label, glyph, width, style):
    background, text, height = STYLES[style]
    y = height // 2
    label = escape(label)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" role="img">
  <title>{label}</title>
  <rect width="{width}" height="{height}" rx="7" fill="{background}"/>
  <path transform="translate(11 {y - 8})" d="{ICONS[glyph]}" fill="none" stroke="{text}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
  <text x="{(width + 23) / 2:g}" y="{y + 5}" text-anchor="middle" fill="{text}" font-family="-apple-system,BlinkMacSystemFont,Segoe UI,Arial,PingFang SC,Microsoft YaHei,sans-serif" font-size="{14 if height == 36 else 13}" font-weight="600">{label}</text>
</svg>
'''


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Fail on missing or stale badges")
    check = parser.parse_args().check
    if not check:
        OUT.mkdir(parents=True, exist_ok=True)
    for name, *spec in BADGES:
        path = OUT / (name + ".svg")
        expected = render(*spec)
        if check:
            if not path.is_file() or path.read_text(encoding="utf-8") != expected:
                raise SystemExit(f"Run python3 script/render_readme_badges.py to refresh {path.name}")
        else:
            path.write_text(expected, encoding="utf-8")
    print(f"{len(BADGES)} README badges for v{VERSION} {'checked' if check else 'written'}")
