#!/bin/bash
# Prepare a release: check that everything is committed and green, then tag it.
# Pushing the tag makes GitHub Actions build and publish the DMG and CLI archives.
#
# Usage: bump the version in Cargo.toml, describe it in CHANGES.md, commit, then
#   ./scripts/release.sh

set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)
TAG="v$VERSION"

if [ -n "$(git status --porcelain)" ]; then
    echo "❌ Commit your changes first."
    exit 1
fi
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    echo "❌ $TAG exists already. Raise the version in Cargo.toml."
    exit 1
fi
if ! grep -q "^# TidyMac $VERSION" CHANGES.md; then
    echo "❌ CHANGES.md has no section for $VERSION."
    exit 1
fi

cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test

git tag -a "$TAG" -m "TidyMac $VERSION"
echo "✅ Tagged $TAG. Publish it with: git push origin $TAG"
