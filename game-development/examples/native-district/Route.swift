import Foundation

// The replay generates the same controls used by a human; it never writes world state.
struct DistrictRoute {
    private enum Stage { case walkOut, enter, releaseEnter, outbound, turn, inbound, brake, exit, releaseExit, returnZ, returnX, done }
    private var stage: Stage = .walkOut
    private var startedAt: Float?
    private(set) var waypoint = "shop"
    private(set) var visited: Set<String> = ["shop"]
    private(set) var failure: String?
    var finished: Bool { stage == .done && failure == nil }

    mutating func nextInput(world: DistrictWorld) -> DistrictInput {
        if startedAt == nil { startedAt = world.time }
        guard failure == nil, stage != .done else { return DistrictInput() }
        if world.time - (startedAt ?? 0) > 100 {
            failure = "Route timed out at \(waypoint) (x=\(world.playerX), z=\(world.playerZ))"
            return DistrictInput()
        }
        var input = DistrictInput()
        switch stage {
        case .walkOut:
            if world.playerX > 4 { input.moveX = -1 }
            else { mark("doorway"); stage = .enter; input.enterExit = true }
        case .enter:
            if world.inCar && world.interactionPose.phase == .seated { mark("car entered"); stage = .releaseEnter }
            else if world.interactionPose.phase == .idle { failure = "Car entry missed" }
        case .releaseEnter:
            stage = .outbound
        case .outbound:
            guard world.inCar else { failure = "Left car before outbound"; break }
            if world.car.z > 108 {
                guard visited.contains("crossing yield"), world.visualCells.contains(4) else { failure = "Missing crossing yield or distant cell"; break }
                mark("district outbound"); stage = .turn
            } else {
                let crossing = world.pedestrians.contains { $0.crossing && $0.z > world.car.z && $0.z - world.car.z < 9 && abs($0.x - world.car.x) < 3 }
                if crossing {
                    if abs(world.car.speed) < 0.3 { mark("crossing yield") }
                    input.throttle = world.car.speed > 0.3 ? -1 : 0
                } else { input.throttle = world.car.speed < 5 ? 0.7 : 0 }
            }
        case .turn:
            if world.car.heading <= -.pi { mark("u-turn"); stage = .inbound }
            else { input.steer = -1; input.throttle = world.car.speed < 3 ? 0.5 : 0 }
        case .inbound:
            if world.car.z < 12 { mark("district return"); stage = .brake }
            else { input.throttle = world.car.speed < 5 ? 0.7 : 0 }
        case .brake:
            if abs(world.car.speed) < 0.8 { stage = .exit; input.enterExit = true }
            else { input.throttle = -1 }
        case .exit:
            if !world.inCar && world.interactionPose.phase == .idle {
                guard world.pedestrians.contains(where: { $0.id == 100 }) else { failure = "First resident missing on reentry"; break }
                mark("car exited"); stage = .releaseExit
            } else if world.interactionPose.phase == .seated { failure = "Car exit missed" }
        case .releaseExit:
            stage = .returnZ
        case .returnZ:
            if world.playerZ > 7.6 { input.moveZ = -1 }
            else if world.playerZ < 7.4 { input.moveZ = 1 }
            else { stage = .returnX }
        case .returnX:
            if world.playerX < 7 { input.moveX = 1 }
            else { mark("shop return"); stage = .done }
        case .done: break
        }
        return input
    }

    private mutating func mark(_ name: String) { waypoint = name; visited.insert(name) }
}
