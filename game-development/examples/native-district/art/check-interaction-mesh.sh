#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/district-pose.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/cache"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var world = DistrictWorld()
world.playerX = world.car.x + DistrictAnchors.standing.x
world.playerZ = world.car.z + DistrictAnchors.standing.z
var pressed = DistrictInput(); pressed.enterExit = true
world.update(dt: 1/60, input: pressed)
for _ in 0..<70 { world.update(dt: 1/60, input: DistrictInput()) }
let pose = world.interactionPose
precondition(pose.phase == .opening && pose.doorAngle < -0.1)
let h = DistrictAnchors.hinge, p = DistrictAnchors.handle, angle = pose.doorAngle
let dx=p.x-h.x, dz=p.z-h.z
let expected = SIMD3(world.car.x+h.x+dx*cos(angle)+dz*sin(angle), p.y, world.car.z+h.z-dx*sin(angle)+dz*cos(angle))
let vertices = districtDynamicVertices(world: world)
let found = vertices.contains { v in
    let delta = v.position - expected
    return v.color.x > 0.5 && v.color.x < 0.8 && v.color.y > 0.5 && v.color.z > 0.4 &&
        sqrt(delta.x*delta.x+delta.y*delta.y+delta.z*delta.z) < 0.13
}
precondition(found, "Door handle mesh did not follow the shared hinge and handle anchors")
precondition(vertices.count < 100_000 && vertices.count % 3 == 0)
precondition(vertices.allSatisfy { v in
    [v.position.x,v.position.y,v.position.z,v.normal.x,v.normal.y,v.normal.z].allSatisfy(\.isFinite) &&
    abs(v.position.x) < 20 && v.position.y > -1 && v.position.y < 5 && v.position.z > -4 && v.position.z < 150
})
print("PASS: opening door mesh follows shared handle/hinge anchors at angle \(angle)")
for _ in 0..<160 { world.update(dt: 1/60, input: DistrictInput()) }
precondition(world.interactionPose.phase == .seated)
let wheel = DistrictAnchors.wheelCenter
for hand in [world.interactionPose.leftHand,world.interactionPose.rightHand] {
    let radius = hypot(hand.x-wheel.x,hand.y-wheel.y)
    precondition(radius >= 0.17 && radius <= 0.22 && abs(hand.z-wheel.z)<0.001)
}
let seatedVertices = districtDynamicVertices(world: world)
precondition(seatedVertices.count < 100_000 && seatedVertices.count % 3 == 0)
print("PASS: seated hand anchors lie on steering rim; dynamic mesh has \(seatedVertices.count) vertices")
SWIFT
swiftc -module-cache-path "$tmp/cache" "$here/World.swift" "$here/LampAsset.swift" "$here/TextureAssets.swift" "$here/Environment.swift" "$here/Art.swift" "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
