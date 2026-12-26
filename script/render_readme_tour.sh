#!/usr/bin/env bash
# Local documentation tooling only. The application has no dependency on cgif or ImageMagick.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-docs/brand}"
work="$(mktemp -d "${TMPDIR:-/tmp}/minddesk-tour.XXXXXX")"
trap 'rm -rf -- "$work"' EXIT
prefix="${CGIF_PREFIX:-$(brew --prefix cgif)}"
swiftc -parse-as-library -O -import-objc-header "$prefix/include/cgif.h" -L "$prefix/lib" -lcgif \
  script/render_readme_tour.swift -o "$work/render"
mkdir -p "$out"
for lang in en zh; do
  frames="$work/$lang"
  "$work/render" samples "$frames" "$lang"
  cmp "$frames/000.png" "$frames/320.png"
  magick "$frames"/[0-3]??.png -append -alpha off -colorspace sRGB +dither -colors 242 \
    -unique-colors -depth 8 "rgb:$frames/palette.rgb"
  "$work/render" gif "$frames" "$lang"
  cp "$frames/000.png" "$out/workspace-tour-$lang.png"
  cp "$frames/tour.gif" "$out/workspace-tour-$lang.gif"
done
