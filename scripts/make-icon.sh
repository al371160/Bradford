#!/bin/sh
# Regenerates the app icon from the logo shape.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
mkdir "$work/AppIcon.iconset"
swiftc -parse-as-library -o "$work/make-icon" Sources/Bradford/Logo.swift scripts/make-icon.swift
"$work/make-icon" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o Support/AppIcon.icns
cp "$work/AppIcon.iconset/icon_256x256@2x.png" "${1:-$work/preview.png}"
rm -rf "$work"
