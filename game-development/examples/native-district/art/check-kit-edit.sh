#!/bin/sh
# Verify one source edit propagates to lamps in both streamed blocks.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/district-kit.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/cache"
cp "$here/World.swift" "$tmp/World.swift"
sed 's/static let lampHeight: Float = 4.8/static let lampHeight: Float = 5.4/' "$here/Art.swift" > "$tmp/Art.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let vertices = districtStaticVertices(cell: 0) + districtStaticVertices(cell: 1)
for z: Float in [4, 28] {
    let found = vertices.contains { abs($0.position.x - 5.45) < 0.001 && abs($0.position.y - 5.4) < 0.001 && abs($0.position.z - z) < 0.001 }
    guard found else { fatalError("Edited lamp missing at z=\(z)") }
}
print("PASS: edited 5.4 m lamp geometry appears in workshop and quay cells")
SWIFT
swiftc -module-cache-path "$tmp/cache" "$tmp/World.swift" "$here/LampAsset.swift" "$here/TextureAssets.swift" "$here/Environment.swift" "$tmp/Art.swift" "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
