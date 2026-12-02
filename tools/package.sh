#!/usr/bin/env bash
# Builds the release archive: dist/ThreatIndicator-<version>.zip with one top-level
# ThreatIndicator/ folder holding only what the game loads (the .toc, the files it
# lists, Media/*.tga, LICENSE). Also writes dist/CHANGELOG-<version>.md.
# Usage (from the repository root): bash tools/package.sh   (needs zip)
set -euo pipefail

NAME=ThreatIndicator
TOC="$NAME.toc"
version=$(sed -n 's/^## Version: *//p' "$TOC" | tr -d '\r')
[ -n "$version" ] || { echo "no version in $TOC" >&2; exit 1; }

rm -rf dist
mkdir -p "dist/$NAME/Media"
cp "$TOC" LICENSE "dist/$NAME/"
grep -v '^\s*#' "$TOC" | tr -d '\r' | sed '/^\s*$/d' | while read -r f; do
    [ -f "$f" ] || { echo "listed in $TOC but missing: $f" >&2; exit 1; }
    cp "$f" "dist/$NAME/"
done
cp Media/*.tga "dist/$NAME/Media/"

awk -v v="## $version" '$0 == v { on = 1; next } on && /^## / { exit } on' CHANGELOG.md > "dist/CHANGELOG-$version.md"
[ -s "dist/CHANGELOG-$version.md" ] || { echo "CHANGELOG.md has no section for $version" >&2; exit 1; }

if command -v zip > /dev/null; then
    (cd dist && zip -qr "$NAME-$version.zip" "$NAME")
else   # Windows without zip: PowerShell's archiver
    powershell.exe -NoProfile -Command "Compress-Archive -Path 'dist/$NAME' -DestinationPath 'dist/$NAME-$version.zip' -Force"
fi
echo "dist/$NAME-$version.zip"
