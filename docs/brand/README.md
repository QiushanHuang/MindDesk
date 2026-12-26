# MindDesk identity

Connected cards form an M above a desk line. The two paper cards represent reference material; the mint card turns that material into a next step.

- Deep blue: #132D46
- Paper: #F3F5EE
- Mint: #70D7C7
- Vector master: minddesk-logo.svg
- App raster: ../../Sources/MindDesk/Resources/AppIcon.png
- Maintainer: [Qiushan (QiushanHuang)](https://github.com/QiushanHuang)

Render a PNG with `swift script/render_brand.swift OUTPUT.png 1024` from the repository root. Build the macOS icon from the standard 16–512 point iconset sizes, including 2× variants, using iconutil. Keep the mark square with its transparent outer margin.

## README tour

The [English](workspace-tour-en.gif) and [简体中文](workspace-tour-zh.gif) banners follow one night shoot through connected references, a quick note, a task and Quick Open. The illustrations are drawn in AppKit. For screenshots of the app, see the [native previews](../screenshots/README.md).

Both editions use a 1600 × 352 canvas. Each loop lasts 12.8 seconds at 25 frames per second. The renderer samples a full cycle and checks that the virtual frame after frame 319 is identical to frame 0 before encoding. The [English](workspace-tour-en.png) and [Chinese](workspace-tour-zh.png) posters are the first frames. The README offers them as direct links and as reduced-motion sources.

To rebuild the artwork on macOS, use Xcode, ImageMagick 7 and cgif. The renderer finds cgif via Homebrew or `CGIF_PREFIX`. These tools are only needed for regenerating the animation. The SVG badges use Python 3 and the repository’s `VERSION`.

```sh
./script/render_readme_tour.sh
python3 script/render_readme_badges.py
./script/verify_release_metadata.sh
```

An optional output directory argument to `render_readme_tour.sh` lets you inspect a new render before replacing the checked-in assets.
