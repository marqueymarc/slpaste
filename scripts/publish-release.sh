#!/bin/bash
# One-shot publisher for GitHub repo, v0.1.0 universal release, and Homebrew tap.
# Prerequisite: gh auth login -h github.com
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="0.1.0"
OWNER="${GITHUB_OWNER:-marqueymarc}"
REPO="slpaste"
TAP_REPO="homebrew-tap"
TARBALL="dist/${REPO}-${VERSION}-macos-universal.tar.gz"

echo "=== 1. Verifying GitHub CLI auth ==="
gh auth status -h github.com

echo "=== 2. Building universal binary & tarball ==="
./scripts/build-universal.sh
BIN_DIR="$(swift build --show-bin-path -c release --arch arm64 --arch x86_64)"
mkdir -p dist
tar -czf "$TARBALL" -C "$BIN_DIR" slpaste
SHA="$(shasum -a 256 "$TARBALL" | awk '{print $1}')"
echo "Tarball SHA256: $SHA"

# Update Formula SHA256 to match freshly built tarball
sed -i '' "s/sha256 \"[a-f0-9]*\"/sha256 \"${SHA}\"/" Formula/slpaste.rb
sed -i '' "s/marqueymarc/${OWNER}/g" Formula/slpaste.rb

echo "=== 3. Creating & pushing GitHub repo (${OWNER}/${REPO}) ==="
if ! gh repo view "${OWNER}/${REPO}" >/dev/null 2>&1; then
    gh repo create "${OWNER}/${REPO}" --public \
        --description "pbpaste for your current macOS text selection — Accessibility-first, non-destructive, launcher-aware" \
        --source=. --remote=origin --push
else
    git push -u origin main
fi

echo "=== 4. Creating GitHub Release v${VERSION} ==="
if ! gh release view "v${VERSION}" --repo "${OWNER}/${REPO}" >/dev/null 2>&1; then
    gh release create "v${VERSION}" "$TARBALL" \
        --repo "${OWNER}/${REPO}" \
        --title "slpaste v${VERSION}" \
        --notes "Initial release of slpaste — \`pbpaste\` for your current macOS text selection. Includes universal binary (arm64 + x86_64)."
else
    gh release upload "v${VERSION}" "$TARBALL" --repo "${OWNER}/${REPO}" --clobber
fi

echo "=== 5. Publishing Homebrew tap (${OWNER}/${TAP_REPO}) ==="
TMP_TAP="$(mktemp -d)"
trap 'rm -rf "$TMP_TAP"' EXIT
if ! gh repo view "${OWNER}/${TAP_REPO}" >/dev/null 2>&1; then
    gh repo create "${OWNER}/${TAP_REPO}" --public --description "Homebrew tap for ${OWNER}" --clone -- "$TMP_TAP"
else
    gh repo clone "${OWNER}/${TAP_REPO}" "$TMP_TAP"
fi
mkdir -p "$TMP_TAP/Formula"
cp Formula/slpaste.rb "$TMP_TAP/Formula/slpaste.rb"
(
    cd "$TMP_TAP"
    git add Formula/slpaste.rb
    git commit -m "Add slpaste ${VERSION}" || true
    git push -u origin HEAD
)

echo ""
echo "🎉 Published!"
echo "   Repo:    https://github.com/${OWNER}/${REPO}"
echo "   Release: https://github.com/${OWNER}/${REPO}/releases/tag/v${VERSION}"
echo "   Install: brew install ${OWNER}/tap/slpaste"
