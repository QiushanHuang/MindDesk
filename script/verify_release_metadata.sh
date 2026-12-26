#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(tr -d '[:space:]' <"$ROOT_DIR/VERSION")"
README="$ROOT_DIR/README.md"
RELEASE_NOTES="$ROOT_DIR/docs/releases/v$VERSION.md"

fail() {
  echo "$1" >&2
  exit 1
}

require_file() {
  [[ -f "$1" ]] || fail "Missing required file: $1"
}

require_contains() {
  local file="$1"
  local needle="$2"
  grep -Fq "$needle" "$file" || fail "$file must contain: $needle"
}

reject_contains() {
  local file="$1"
  local needle="$2"
  ! grep -Fq "$needle" "$file" || fail "$file contains stale text: $needle"
}

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION must be semantic x.y.z, got: ${VERSION:-<empty>}"
require_file "$README"
require_file "$RELEASE_NOTES"

python3 "$ROOT_DIR/script/render_readme_badges.py" --check
python3 "$ROOT_DIR/script/verify_readme.py"
require_contains "$README" "alt=\"Release v$VERSION\""
require_contains "$README" "alt=\"当前版本 v$VERSION\""
require_contains "$ROOT_DIR/docs/INSTALL.txt" "MindDesk $VERSION ("
require_contains "$ROOT_DIR/docs/user-manual.md" "releases/tag/v$VERSION"
require_contains "$ROOT_DIR/CHANGELOG.md" "docs/releases/v$VERSION.md"
reject_contains "$README" "Move from ad-hoc signed builds toward notarized Developer ID releases"
reject_contains "$README" "从 ad-hoc signed 构建升级到 Developer ID notarized 正式发布"

require_contains "$RELEASE_NOTES" "# MindDesk v$VERSION"
require_contains "$RELEASE_NOTES" "## Installation"
require_contains "$RELEASE_NOTES" "## Verification"
require_contains "$RELEASE_NOTES" "## 中文更新说明"
reject_contains "$RELEASE_NOTES" "should be validated"
reject_contains "$RELEASE_NOTES" "Image-Derived Update Table"

echo "Release metadata ok for v$VERSION"
