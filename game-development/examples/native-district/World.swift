import Foundation

struct DistrictInput {
    var throttle: Float = 0
    var steer: Float = 0
    var moveX: Float = 0
    var moveZ: Float = 0
    var enterExit = false
    var rain: Float = 0
}

struct DistrictCar {
    var x: Float = 1.5
    var z: Float = 8
    var heading: Float = 0
    var speed: Float = 0
}

struct DistrictPedestrian {
    let id: Int
    var x: Float
    var z: Float
    var crossing: Bool
}

struct DistrictTraffic {
    let id: Int
    var x: Float
    var z: Float
    var heading: Float
    var speed: Float
}

struct DistrictPoint {
    var x: Float
    var y: Float
    var z: Float
}

enum DistrictAnchors {
    static let hinge = DistrictPoint(x: 0.9, y: 0.70, z: 0.55)
    static let handle = DistrictPoint(x: 0.94, y: 0.88, z: -0.65)
    static let seat = DistrictPoint(x: 0.36, y: 1.25, z: -0.32)
    static let standing = DistrictPoint(x: 1.55, y: 1.40, z: -0.65)
    static let wheelCenter = DistrictPoint(x: 0.36, y: 1.20, z: 0.36)
    static let leftGrip = DistrictPoint(x: 0.19, y: 1.22, z: 0.36)
    static let rightGrip = DistrictPoint(x: 0.53, y: 1.22, z: 0.36)
}

enum DistrictInteractionPhase: String {
    case idle, approach, opening, boarding, closing, seated, exitOpening, exiting, exitClosing
}

struct DistrictInteractionPose {
    var phase: DistrictInteractionPhase = .idle
    var progress: Float = 0
    var body = DistrictAnchors.seat
    var leftHand = DistrictAnchors.leftGrip
    var rightHand = DistrictAnchors.rightGrip
    var doorAngle: Float = 0
}

// A small deterministic district. Cell IDs are stable world coordinates, not load-order IDs.
struct DistrictWorld {
    static let cellLength: Float = 24
    static let firstCell = 0
    static let lastCell = 5
    var playerX: Float = 7
    var playerZ: Float = 7
    var heading: Float = 0
    var cameraX: Float = 7
    var cameraY: Float = 2.5
    var cameraZ: Float = 1
    var cameraHeading: Float = 0
    var inCar = false
    var car = DistrictCar()
    private(set) var pedestrians: [DistrictPedestrian] = []
    private(set) var traffic: [DistrictTraffic] = []
    private(set) var wetness: Float = 0
    private(set) var playerWetness: Float = 0
    private(set) var visualCells: [Int] = []
    private(set) var collisionCells: [Int] = []
    private(set) var time: Float = 0
    private(set) var interactionPose = DistrictInteractionPose()
    private var interactionDirection = 0
    private var interactionTime: Float = 0
    private var approachStart = DistrictPoint(x: 0, y: 1.40, z: 0)
    private var enterWasDown = false

    init() { refreshResidents(); updateCamera() }

    mutating func update(dt: Float, input: DistrictInput) {
        // Substeps prevent tunneling and make unusually long frames bounded.
        var remaining = max(0, min(dt, 0.25))
        let pressed = input.enterExit && !enterWasDown
        enterWasDown = input.enterExit
        if pressed && interactionDirection == 0 {
            if inCar && abs(car.speed) < 0.8 {
                car.speed = 0
                interactionDirection = -1
                interactionTime = 0
            } else if !inCar && hypot(playerX - car.x, playerZ - car.z) < 2.8 {
                let dx = playerX - car.x, dz = playerZ - car.z
                let localX = dx * cos(car.heading) - dz * sin(car.heading)
                if localX > 0 {
                    approachStart = DistrictPoint(x: localX, y: DistrictAnchors.standing.y, z: dx * sin(car.heading) + dz * cos(car.heading))
                    interactionDirection = 1
                    interactionTime = 0
                }
            }
        }
        while remaining > 0 {
            let step = min(remaining, 1 / Float(60))
            time += step
            refreshResidents()
            if interactionDirection != 0 { advanceInteraction(step) }
            else if inCar { drive(step, input) } else { walk(step, input) }
            let rain = clamp(input.rain, 0, 1)
            wetness = clamp(wetness + (rain * 0.045 - (1 - rain) * 0.012) * step, 0, 1)
            let sheltered = !inCar && playerX >= 5.5 && playerZ < 16
            playerWetness = clamp(playerWetness + (rain > 0 && !sheltered && !inCar ? rain * 0.09 : -0.025) * step, 0, 1)
            remaining -= step
        }
        refreshResidents()
        updateCamera()
    }

    private mutating func walk(_ dt: Float, _ input: DistrictInput) {
        let mx = clamp(input.moveX, -1, 1), mz = clamp(input.moveZ, -1, 1)
        let length = max(1, hypot(mx, mz))
        let nx = clamp(playerX + mx / length * 3.2 * dt, -10.4, 11.2)
        let nz = clamp(playerZ + mz / length * 3.2 * dt, 0, 143)
        // Cars and pedestrians remain solid on foot.
        if !hitsBuildings(fromX: playerX, fromZ: playerZ, toX: nx, toZ: nz, radius: 0.25)
            && !blocksMotion(fromX: playerX, fromZ: playerZ, toX: nx, toZ: nz, obstacleX: car.x, obstacleZ: car.z, radius: 1.15)
            && !pedestrians.contains(where: { blocksMotion(fromX: playerX, fromZ: playerZ, toX: nx, toZ: nz, obstacleX: $0.x, obstacleZ: $0.z, radius: 0.7) })
            && !traffic.contains(where: { blocksMotion(fromX: playerX, fromZ: playerZ, toX: nx, toZ: nz, obstacleX: $0.x, obstacleZ: $0.z, radius: 1.15) }) {
            playerX = nx; playerZ = nz
        }
        if hypot(mx, mz) > 0.01 { heading = atan2(mx, mz) }
    }

    private mutating func advanceInteraction(_ dt: Float) {
        interactionTime += dt
        let stand = DistrictAnchors.standing
        var phase: DistrictInteractionPhase
        var p: Float
        var body: DistrictPoint
        var angle: Float
        var left: DistrictPoint
        var right: DistrictPoint
        if interactionDirection > 0 {
            if interactionTime < 0.8 {
                phase = .approach; p = interactionTime / 0.8
                body = mixPoint(approachStart, stand, p); angle = 0
                left = mixPoint(relaxedHand(body, -1), DistrictAnchors.leftGrip, 0)
                right = mixPoint(relaxedHand(body, 1), DistrictAnchors.handle, p)
            } else if interactionTime < 1.5 {
                phase = .opening; p = (interactionTime - 0.8) / 0.7
                body = stand; angle = -1.05 * p
                left = relaxedHand(body, -1); right = doorHandle(angle)
            } else if interactionTime < 2.5 {
                phase = .boarding; p = interactionTime - 1.5
                body = mixPoint(stand, DistrictAnchors.seat, p); angle = -1.05
                left = mixPoint(relaxedHand(stand, -1), DistrictAnchors.leftGrip, p)
                right = doorHandle(angle)
            } else {
                phase = .closing; p = min(1, (interactionTime - 2.5) / 0.7)
                body = DistrictAnchors.seat; angle = -1.05 * (1 - p)
                left = DistrictAnchors.leftGrip
                right = p < 0.75 ? doorHandle(angle) : mixPoint(doorHandle(angle), DistrictAnchors.rightGrip, (p - 0.75) * 4)
            }
        } else {
            if interactionTime < 0.7 {
                phase = .exitOpening; p = interactionTime / 0.7
                body = DistrictAnchors.seat; angle = -1.05 * p
                left = DistrictAnchors.leftGrip
                right = p < 0.25 ? mixPoint(DistrictAnchors.rightGrip, doorHandle(angle), p * 4) : doorHandle(angle)
            } else if interactionTime < 1.7 {
                phase = .exiting; p = interactionTime - 0.7
                body = mixPoint(DistrictAnchors.seat, stand, p); angle = -1.05
                left = mixPoint(DistrictAnchors.leftGrip, relaxedHand(stand, -1), p)
                right = doorHandle(angle)
            } else {
                phase = .exitClosing; p = min(1, (interactionTime - 1.7) / 0.7)
                body = stand; angle = -1.05 * (1 - p)
                left = relaxedHand(body, -1)
                right = p < 0.75 ? doorHandle(angle) : mixPoint(doorHandle(angle), relaxedHand(body, 1), (p - 0.75) * 4)
            }
        }
        interactionPose = DistrictInteractionPose(phase: phase, progress: p, body: body, leftHand: left, rightHand: right, doorAngle: angle)
        playerX = car.x + body.x * cos(car.heading) + body.z * sin(car.heading)
        playerZ = car.z - body.x * sin(car.heading) + body.z * cos(car.heading)
        heading = car.heading
        if interactionTime >= (interactionDirection > 0 ? 3.2 : 2.4) {
            inCar = interactionDirection > 0
            interactionDirection = 0
            if inCar {
                interactionPose = DistrictInteractionPose(phase: .seated, progress: 1, body: DistrictAnchors.seat, leftHand: DistrictAnchors.leftGrip, rightHand: DistrictAnchors.rightGrip, doorAngle: 0)
                playerX = car.x; playerZ = car.z
            } else {
                interactionPose.phase = .idle
            }
        }
    }

    private mutating func drive(_ dt: Float, _ input: DistrictInput) {
        let throttle = clamp(input.throttle, -1, 1)
        car.speed += throttle * (throttle * car.speed < 0 ? 13 : 5) * dt
        if abs(throttle) < 0.01 { car.speed *= max(0, 1 - 1.1 * dt) }
        car.speed = clamp(car.speed, -5, 13)
        car.heading += clamp(input.steer, -1, 1) * car.speed * 0.27 * dt
        let nx = car.x + sin(car.heading) * car.speed * dt
        let nz = car.z + cos(car.heading) * car.speed * dt
        let occupied = pedestrians.contains {
            collisionCells.contains($0.id - 100) && blocksMotion(fromX: car.x, fromZ: car.z, toX: nx, toZ: nz, obstacleX: $0.x, obstacleZ: $0.z, radius: 1.45)
        } || traffic.contains {
            collisionCells.contains($0.id - 200) && blocksMotion(fromX: car.x, fromZ: car.z, toX: nx, toZ: nz, obstacleX: $0.x, obstacleZ: $0.z, radius: 2.2)
        }
        if nx < -8 || nx > 8 || nz < 0 || nz > 143 || occupied || hitsBuildings(fromX: car.x, fromZ: car.z, toX: nx, toZ: nz, radius: 0.9) {
            car.speed = 0
        } else {
            car.x = nx; car.z = nz
        }
        playerX = car.x; playerZ = car.z; heading = car.heading
    }

    private mutating func updateCamera() {
        cameraHeading = heading
        let distance: Float = inCar ? 8 : 5
        cameraX = playerX - sin(heading) * distance
        cameraZ = playerZ - cos(heading) * distance
        cameraY = inCar ? 4.5 : 2.7
    }

    private mutating func refreshResidents() {
        let cell = Int(floor(playerZ / Self.cellLength))
        visualCells = (max(Self.firstCell, cell - 2)...min(Self.lastCell, cell + 2)).map { $0 }
        collisionCells = (max(Self.firstCell, cell - 1)...min(Self.lastCell, cell + 1)).map { $0 }
        // Each actor's state derives from global time and stable identity, not cell load order.
        pedestrians = visualCells.map { id in
            let phase = (time + Float(id) * 3).truncatingRemainder(dividingBy: 24)
            let crossing = phase < 8 || (phase >= 12 && phase < 20)
            let x: Float = phase < 8 ? -5 + phase * 1.25 : (phase < 12 ? 5 : (phase < 20 ? 5 - (phase - 12) * 1.25 : -5))
            return DistrictPedestrian(id: 100 + id, x: x, z: Float(id) * Self.cellLength + 18, crossing: crossing)
        }
        // Sparse oncoming traffic; stable time/ID prevents duplicate actors on re-entry.
        traffic = visualCells.filter { $0 % 2 == 1 }.map { id in
            let phase = time * 0.2 + Float(id) * 0.7
            let dx: Float = 0.12 * cos(phase), dz: Float = -2 * sin(phase)
            return DistrictTraffic(id: 200 + id, x: -2 + 0.6 * sin(phase), z: Float(id) * Self.cellLength + 12 + 10 * cos(phase), heading: atan2(dx, dz), speed: hypot(dx, dz))
        }
    }
}

private func clamp(_ value: Float, _ lower: Float, _ upper: Float) -> Float {
    max(lower, min(upper, value))
}

private func mixPoint(_ a: DistrictPoint, _ b: DistrictPoint, _ t: Float) -> DistrictPoint {
    let t = clamp(t, 0, 1)
    return DistrictPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, z: a.z + (b.z - a.z) * t)
}

private func relaxedHand(_ body: DistrictPoint, _ side: Float) -> DistrictPoint {
    DistrictPoint(x: body.x + side * 0.32, y: body.y - 0.15, z: body.z)
}

private func doorHandle(_ angle: Float) -> DistrictPoint {
    let hinge = DistrictAnchors.hinge, handle = DistrictAnchors.handle
    let dx = handle.x - hinge.x, dz = handle.z - hinge.z
    return DistrictPoint(x: hinge.x + dx * cos(angle) + dz * sin(angle), y: handle.y, z: hinge.z - dx * sin(angle) + dz * cos(angle))
}

private func blocksMotion(fromX: Float, fromZ: Float, toX: Float, toZ: Float, obstacleX: Float, obstacleZ: Float, radius: Float) -> Bool {
    let before = hypot(fromX - obstacleX, fromZ - obstacleZ)
    let after = hypot(toX - obstacleX, toZ - obstacleZ)
    // An actor can move into a stopped vehicle; allow the vehicle to escape overlap.
    return after < radius && after < before
}

private func hitsBuildings(fromX: Float, fromZ: Float, toX: Float, toZ: Float, radius: Float) -> Bool {
    func distance(_ x: Float, _ z: Float, _ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) -> Float {
        if x >= x0 && x <= x1 && z >= z0 && z <= z1 {
            return -min(x - x0, x1 - x, z - z0, z1 - z)
        }
        return hypot(x - clamp(x, x0, x1), z - clamp(z, z0, z1))
    }
    func blocks(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) -> Bool {
        let before = distance(fromX, fromZ, x0, x1, z0, z1)
        let after = distance(toX, toZ, x0, x1, z0, z1)
        return after < radius && after < before
    }
    if blocks(5.5, 5.7, 0, 6) || blocks(5.5, 5.7, 9, 15) || blocks(11.275, 11.525, 0, 15) || blocks(5.5, 11.5, 0, 0.2) || blocks(5.5, 11.5, 14.8, 15) { return true }
    for cell in 1...5 {
        let z = Float(cell) * 24
        if blocks(6.5, 11.5, z + 5, z + 13) || blocks(7.3, 10.3, z + 17.65, z + 20.35) { return true }
    }
    return false
}
