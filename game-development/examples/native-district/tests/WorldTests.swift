import Foundation

@main struct WorldTests {
    static func main() {
        let dt: Float = 1 / 60
        for rain: Float in [0, 1] {
            var replayWorld = DistrictWorld()
            var route = DistrictRoute()
            var ticks = 0
            while !route.finished && route.failure == nil && ticks < 6000 {
                var input = route.nextInput(world: replayWorld)
                input.rain = rain
                replayWorld.update(dt: dt, input: input)
                ticks += 1
            }
            precondition(route.finished, "replay failed (rain \(rain)): \(route.failure ?? route.waypoint), x \(replayWorld.playerX), z \(replayWorld.playerZ)")
            precondition(route.visited == Set(["shop", "doorway", "car entered", "crossing yield", "district outbound", "u-turn", "district return", "car exited", "shop return"]))
            print("PASS: shared route with rain \(rain) in \(ticks) ticks")
        }
        var wall = DistrictWorld()
        wall.playerZ = 3
        var left = DistrictInput(); left.moveX = -1
        for _ in 0..<60 { wall.update(dt: dt, input: left) }
        precondition(wall.playerX > 5.9, "shop wall must block walking")
        var door = DistrictWorld()
        for _ in 0..<60 { door.update(dt: dt, input: left) }
        precondition(door.playerX < 4, "shop door must allow walking")
        var interaction = DistrictWorld()
        for _ in 0..<60 { interaction.update(dt: dt, input: left) }
        var action = DistrictInput(); action.enterExit = true
        interaction.update(dt: dt, input: action)
        var entryPhases: [DistrictInteractionPhase] = []
        var touchedHandle = false, lowered = false
        for _ in 0..<210 {
            interaction.update(dt: dt, input: DistrictInput())
            let pose = interaction.interactionPose
            if entryPhases.last != pose.phase { entryPhases.append(pose.phase) }
            if pose.phase == .opening && pose.progress > 0.3 {
                let a = pose.doorAngle, h = DistrictAnchors.hinge, handle = DistrictAnchors.handle
                let x = h.x + (handle.x-h.x)*cos(a) + (handle.z-h.z)*sin(a)
                let z = h.z - (handle.x-h.x)*sin(a) + (handle.z-h.z)*cos(a)
                precondition(hypot(pose.rightHand.x-x, pose.rightHand.z-z) < 0.001 && abs(pose.rightHand.y-handle.y) < 0.001, "hand must follow moving handle")
                touchedHandle = true
            }
            if pose.phase == .boarding && pose.progress > 0.8 && pose.body.y < DistrictAnchors.standing.y { lowered = true }
        }
        precondition(entryPhases == [.approach, .opening, .boarding, .closing, .seated] && touchedHandle && lowered, "entry phase order and lowering")
        let seated = interaction.interactionPose
        precondition(abs(seated.rightHand.x-DistrictAnchors.rightGrip.x) < 0.001 && abs(seated.rightHand.z-DistrictAnchors.rightGrip.z) < 0.001 && abs(seated.leftHand.x-DistrictAnchors.leftGrip.x) < 0.001, "wheel grip anchors")
        for hand in [seated.leftHand, seated.rightHand] {
            let center = DistrictAnchors.wheelCenter
            let radius = hypot(hand.x - center.x, hand.y - center.y)
            precondition(radius >= 0.17 && radius <= 0.22 && abs(hand.z - center.z) < 0.001, "hand center must lie on wheel rim")
        }
        var gas = DistrictInput(); gas.throttle = 1
        for _ in 0..<50 { interaction.update(dt: dt, input: gas) }
        interaction.update(dt: dt, input: action)
        precondition(interaction.inCar && interaction.interactionPose.phase == .seated, "moving exit must be rejected")
        for _ in 0..<400 { interaction.update(dt: dt, input: DistrictInput()) }
        interaction.update(dt: dt, input: action)
        var exitPhases: [DistrictInteractionPhase] = []
        for _ in 0..<160 {
            interaction.update(dt: dt, input: DistrictInput())
            let phase = interaction.interactionPose.phase
            if exitPhases.last != phase { exitPhases.append(phase) }
        }
        precondition(exitPhases == [.exitOpening, .exiting, .exitClosing, .idle] && !interaction.inCar, "exit phase order")
        print("PASS: timed entry/exit, moving-exit rejection, handle and grip anchors")
        var facade = DistrictWorld()
        facade.inCar = true; facade.car.x = 4; facade.car.z = 3; facade.car.heading = .pi / 2
        var forward = DistrictInput(); forward.throttle = 1
        for _ in 0..<120 { facade.update(dt: dt, input: forward) }
        precondition(facade.car.x < 4.7, "shop facade must block car")
        var continuity = DistrictWorld()
        var lastX = continuity.pedestrians.first { $0.id == 100 }!.x
        for _ in 0..<3000 {
            continuity.update(dt: dt, input: DistrictInput())
            let x = continuity.pedestrians.first { $0.id == 100 }!.x
            precondition(abs(x - lastX) < 0.04, "pedestrian wrapped discontinuously")
            lastX = x
        }
        print("PASS: doorway, blocked facade, continuous crossing")
        var trafficWorld = DistrictWorld()
        var previousTraffic = trafficWorld.traffic.first { $0.id == 201 }!
        for _ in 0..<4000 {
            trafficWorld.update(dt: dt, input: DistrictInput())
            let actor = trafficWorld.traffic.first { $0.id == 201 }!
            let dx = actor.x - previousTraffic.x, dz = actor.z - previousTraffic.z
            precondition(hypot(dx, dz) < 0.04, "traffic moved discontinuously")
            precondition(dx * sin(actor.heading) + dz * cos(actor.heading) > 0, "traffic heading must follow motion")
            previousTraffic = actor
        }
        var foot = DistrictWorld()
        let vehicle = foot.traffic.first { $0.id == 201 }!
        foot.playerX = vehicle.x + 1.2; foot.playerZ = vehicle.z
        var toward = DistrictInput(); toward.moveX = -1
        for _ in 0..<10 { foot.update(dt: dt, input: toward) }
        let nearest = foot.traffic.first { $0.id == 201 }!
        precondition(hypot(foot.playerX - nearest.x, foot.playerZ - nearest.z) >= 1.14, "walking into traffic must be blocked")
        foot.playerX = nearest.x + 0.5; foot.playerZ = nearest.z
        let overlapX = foot.playerX
        var away = DistrictInput(); away.moveX = 1
        for _ in 0..<20 { foot.update(dt: dt, input: away) }
        precondition(foot.playerX > overlapX + 0.8, "walking must escape traffic overlap")
        print("PASS: continuous traffic motion, heading, walking collision and overlap escape")
        var w = DistrictWorld()
        func tick(_ input: DistrictInput) {
            let x = w.playerX, z = w.playerZ, wasInCar = w.inCar
            w.update(dt: dt, input: input)
            precondition(hypot(w.playerX - x, w.playerZ - z) < (wasInCar == w.inCar ? 0.3 : 3), "unexpected displacement")
            precondition(w.visualCells.count <= 5 && w.collisionCells.count <= 3)
            precondition(Set(w.pedestrians.map(\.id)).count == w.pedestrians.count)
        }
        for _ in 0..<60 { var i = DistrictInput(); i.moveX = -1; tick(i) }
        var enter = DistrictInput(); enter.enterExit = true; tick(enter)
        for _ in 0..<200 { tick(DistrictInput()) }
        precondition(w.inCar, "shop to car")
        var visited = Set<Int>(); var yielded = false
        for _ in 0..<5000 {
            if w.car.z > 108 { break }
            visited.formUnion(w.visualCells)
            let crossing = w.pedestrians.contains { $0.crossing && $0.z > w.car.z && $0.z - w.car.z < 9 && abs($0.x - w.car.x) < 3 }
            var i = DistrictInput()
            if crossing { i.throttle = w.car.speed > 0.3 ? -1 : 0; yielded = true }
            else { i.throttle = w.car.speed < 5 ? 0.7 : 0 }
            tick(i)
        }
        precondition(yielded && w.car.z > 108 && visited.count >= 5, "outbound route \(w.car.z), yield \(yielded), cells \(visited)")
        for _ in 0..<1200 {
            if w.car.heading <= -.pi { break }
            var i = DistrictInput(); i.steer = -1; i.throttle = w.car.speed < 3 ? 0.5 : 0
            tick(i)
        }
        precondition(w.car.heading <= -.pi, "U-turn at \(w.car.x), \(w.car.z), heading \(w.car.heading)")
        for _ in 0..<5000 {
            if w.car.z < 12 { break }
            var i = DistrictInput(); i.throttle = w.car.speed < 5 ? 0.7 : 0
            tick(i)
        }
        precondition(w.car.z < 12, "return route \(w.car.z), x \(w.car.x)")
        precondition(w.pedestrians.contains { $0.id == 100 }, "stable actor on reentry")
        let beforeReverse = w.car.z
        for _ in 0..<150 { var i = DistrictInput(); i.throttle = -1; tick(i) }
        precondition(w.car.speed < 0 && w.car.z > beforeReverse - 4, "braking and reverse")

        var weather = DistrictWorld()
        var rain = DistrictInput(); rain.rain = 1
        for _ in 0..<600 { weather.update(dt: dt, input: rain) }
        precondition(weather.wetness > 0.4 && weather.playerWetness == 0, "shop shelter")
        rain.moveX = -1
        for _ in 0..<35 { weather.update(dt: dt, input: rain) }
        rain.moveX = 0
        for _ in 0..<600 { weather.update(dt: dt, input: rain) }
        let exposedWetness = weather.playerWetness
        precondition(exposedWetness > 0.5, "rain exposure")
        rain.moveX = 1
        for _ in 0..<40 { weather.update(dt: dt, input: rain) }
        rain.moveX = 0
        for _ in 0..<600 { weather.update(dt: dt, input: rain) }
        precondition(weather.playerWetness < exposedWetness, "shelter drying")
        var overlap = DistrictWorld()
        overlap.inCar = true
        overlap.car.x = overlap.pedestrians[0].x
        overlap.car.z = overlap.pedestrians[0].z
        let overlapStart = overlap.car.z
        var accelerate = DistrictInput(); accelerate.throttle = 1
        for _ in 0..<60 { overlap.update(dt: dt, input: accelerate) }
        precondition(overlap.car.z > overlapStart + 1, "escape actor overlap")
        print("PASS: shop, enter, crossing yield, streamed outbound, U-turn, return and stable re-entry")
        print("PASS: braking/reverse, overlap escape, rain exposure and shelter drying")
    }
}
