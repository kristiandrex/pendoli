#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <version>   (e.g. $0 0.2.0)"
    exit 1
fi

VERSION="$1"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Pendoli"
DMG_PATH="$ROOT_DIR/dist/$APP_NAME.dmg"
TAP_DIR="$(cd "$ROOT_DIR/.." && pwd)/homebrew-tap"
TAG="v$VERSION"

cd "$ROOT_DIR"

# 1. Build, sign, and package the DMG; updates Casks/pendoli.rb with version + sha256.
"$ROOT_DIR/scripts/package.sh" "$VERSION"

# 2. Commit the cask update so the tag includes it.
if ! git diff --quiet; then
    git add "$ROOT_DIR/Casks/pendoli.rb"
    git commit -m "Update cask for v$VERSION"
fi

# 3. Tag and push.
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    echo "Error: tag $TAG already exists." >&2
    exit 1
fi
git tag "$TAG"
git push origin HEAD "$TAG"

# 4. Create the GitHub release with the DMG.
gh release create "$TAG" "$DMG_PATH" \
    --title "$VERSION" \
    --generate-notes

# 5. Publish the updated cask to the Homebrew tap.
if [[ -d "$TAP_DIR/.git" ]]; then
    cp "$ROOT_DIR/Casks/pendoli.rb" "$TAP_DIR/Casks/pendoli.rb"
    git -C "$TAP_DIR" add Casks/pendoli.rb
    if ! git -C "$TAP_DIR" diff --cached --quiet; then
        git -C "$TAP_DIR" commit -m "Update pendoli cask to $VERSION"
        git -C "$TAP_DIR" push
        echo "Tap updated: brew upgrade --cask kristiandrex/tap/pendoli"
    else
        echo "Tap already up to date."
    fi
else
    echo "Warning: no Homebrew tap found at $TAP_DIR; copy Casks/pendoli.rb manually."
fi

echo ""
echo "Done. Release: https://github.com/kristiandrex/pendoli/releases/tag/$TAG"
