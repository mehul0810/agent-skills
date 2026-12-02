#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/district-lamp-edit.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
blender=/Applications/Blender.app/Contents/MacOS/Blender
ruby "$here/art/embed-lamp.rb" "$here/art/district_lamp.obj" "$tmp/current.swift"
cmp "$here/LampAsset.swift" "$tmp/current.swift"
echo 'PASS: embedded source matches the shipped OBJ'
"$blender" -b -noaudio --python "$here/art/inspect_lamp.py" -- "$here/art/district_lamp.obj" > "$tmp/inspect.log" 2>&1
grep REIMPORTED "$tmp/inspect.log"
"$blender" -b -noaudio --python "$here/art/create_lamp.py" -- "$tmp" 0.58 > "$tmp/blender.log" 2>&1
ruby "$here/art/embed-lamp.rb" "$tmp/district_lamp.obj" "$tmp/LampAsset.swift"
mkdir "$tmp/cache"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
for cell in [0,1] {
    let z = Float(cell * 24 + 4)
    let glass = districtStaticVertices(cell: cell).filter { abs($0.position.z-z)<1 && $0.color.x == 1 && $0.color.y == 0.79 }
    guard let reach = glass.map({ abs($0.position.z-z) }).max(), reach > 0.50 else { fatalError("Edited exported shade missing from cell \(cell)") }
    print("PASS: re-exported 0.58 m shade in cell \(cell), transverse reach \(reach)")
}
SWIFT
swiftc -module-cache-path "$tmp/cache" "$here/World.swift" "$tmp/LampAsset.swift" "$here/TextureAssets.swift" "$here/Environment.swift" "$here/Art.swift" "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
