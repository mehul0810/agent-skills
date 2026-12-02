#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ "$#" -ne 1 ]; then
  echo "Usage: $0 /absolute/new/output/path" >&2
  exit 2
fi
case "$1" in /*) ;; *) echo "Output path must be absolute" >&2; exit 2;; esac
if [ -e "$1" ] || [ -L "$1" ]; then echo "Refusing to overwrite: $1" >&2; exit 2; fi
tmp=$(mktemp -d "$(dirname "$1")/.district-build.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
xcrun swiftc -module-cache-path "$tmp/cache" -O -target arm64-apple-macos13.0 World.swift Route.swift LampAsset.swift TextureAssets.swift Environment.swift Art.swift Renderer.swift main.swift -o "$tmp/player" -framework AppKit -framework Metal -framework MetalKit -framework ImageIO
# link(2) publishes the completed executable without replacing an existing path.
/bin/link "$tmp/player" "$1"
