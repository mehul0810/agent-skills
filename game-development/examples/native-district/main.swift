import AppKit
import MetalKit
import Darwin

#if !arch(arm64)
#error("Build the Apple-silicon district for arm64.")
#endif

let usage = """
Native District (macOS arm64, Metal)
  --help                 Show this help without opening a window
  --play                 Open player (WASD, E enter/exit, R rain, C camera, arrows orbit)
  --verify               Replay the complete route twice, with final pixel checks
  --benchmark            Replay the complete route twice without pixel readback
  --inspect NEW_DIR      Replay once and write milestone PNGs to a new directory
Offscreen modes create no window and report no display FPS. Inspect is not a benchmark.
"""
func stats(_ xs: [Double]) -> [String: Any] {
    let s = xs.sorted()
    guard !s.isEmpty else { return ["count": 0, "p50_ms": NSNull(), "p95_ms": NSNull(), "p99_ms": NSNull(), "worst_ms": NSNull()] }
    func pct(_ p: Double) -> Double { s[min(s.count - 1, max(0, Int(ceil(p * Double(s.count))) - 1))] }
    return ["count": s.count, "p50_ms": pct(0.50), "p95_ms": pct(0.95), "p99_ms": pct(0.99), "worst_ms": s.last!]
}
func residentBytes() -> UInt64? {
    var info = mach_task_basic_info(); var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) } }
    return result == KERN_SUCCESS ? info.resident_size : nil
}
func sysctlString(_ name: String) -> String? {
    var size = 0; guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var bytes = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
    return String(cString: bytes)
}
func replay(_ renderer: DistrictRenderer, width: Int, height: Int, checkPixels: Bool, inspectDir: URL? = nil) throws -> [String: Any] {
    renderer.resetMeasurements()
    let memoryBefore = residentBytes()
    let (color, depth) = try makeTargets(device: renderer.device, width: width, height: height)
    var world = DistrictWorld(), route = DistrictRoute(), samples: [Double] = [], visited = Set<Int>(), collision = Set<Int>()
    var maxVisual = 0, maxCollision = 0, memory: [[String: Any]] = []
    var previousVisual: [Int] = [], previousCollision: [Int] = []
    var captures: [String: Any] = [:]
    let captureNames = ["shop": "interior", "car entered": "car-entrance", "crossing yield": "crossing", "district outbound": "quay", "shop return": "return"]
    let started = ProcessInfo.processInfo.systemUptime
    for frame in 0..<7200 {
        let t = ProcessInfo.processInfo.systemUptime
        var input = route.nextInput(world: world)
        if world.time >= 2 && world.time < 38 { input.rain = 1 }
        world.update(dt: 1 / 60, input: input)
        visited.formUnion(world.visualCells); collision.formUnion(world.collisionCells)
        maxVisual = max(maxVisual, world.visualCells.count); maxCollision = max(maxCollision, world.collisionCells.count)
        try renderer.render(world: world, color: color, depthTexture: depth)
        samples.append((ProcessInfo.processInfo.systemUptime - t) * 1000)
        let boundary = world.visualCells != previousVisual || world.collisionCells != previousCollision
        if boundary || frame % 600 == 0 || route.finished {
            memory.append(["frame": frame, "residency_changed": boundary, "visual_cells": world.visualCells, "collision_cells": world.collisionCells,
                           "resident_bytes": residentBytes() as Any? ?? NSNull()])
        }
        previousVisual = world.visualCells; previousCollision = world.collisionCells
        if let dir = inspectDir, let name = captureNames[route.waypoint], captures[name] == nil {
            if name == "quay" {
                renderer.resetCamera()
                try renderer.render(world: world, color: color, depthTexture: depth, cameraControl: CameraControl(mode: 0, orbit: -.pi / 2))
            }
            captures[name] = ["pixels": try renderer.pixelEvidence(color, pngURL: dir.appendingPathComponent(name + ".png")), "frame": frame, "phase": world.interactionPose.phase.rawValue, "camera_mode": 0, "orbit_radians": name == "quay" ? -Float.pi / 2 : 0, "wetness": world.wetness, "time": world.time]
            if name == "quay" { renderer.resetCamera() }
        }
        if let dir = inspectDir {
            let weatherName: String? = !route.visited.contains("u-turn") && world.car.z > 95 ? "wet-road" : (route.visited.contains("u-turn") && world.car.z < 40 && world.inCar ? "drying-road" : nil)
            if let name = weatherName, captures[name] == nil {
                captures[name] = ["pixels": try renderer.pixelEvidence(color, pngURL: dir.appendingPathComponent(name + ".png")), "frame": frame, "camera_mode": 0, "wetness": world.wetness, "time": world.time]
            }
            let phase = world.interactionPose.phase
            let label: String? = phase == .opening && world.interactionPose.progress > 0.4 && world.interactionPose.progress < 0.8 ? "handle" : (phase == .seated && route.visited.contains("car entered") && !route.visited.contains("district outbound") ? "steering" : nil)
            if let label = label, captures[label + "-angle-1"] == nil {
                for angle in 1...2 {
                    let name = label + "-angle-\(angle)"
                    renderer.resetCamera()
                    try renderer.render(world: world, color: color, depthTexture: depth, cameraControl: CameraControl(mode: angle, orbit: 0))
                    captures[name] = ["pixels": try renderer.pixelEvidence(color, pngURL: dir.appendingPathComponent(name + ".png")), "frame": frame, "phase": phase.rawValue, "progress": world.interactionPose.progress, "camera_mode": angle]
                }
                renderer.resetCamera()
            }
        }
        if let failure = route.failure { throw RenderError.message(failure) }
        if route.finished { break }
    }
    renderer.drain()
    let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
    let memoryAfter = residentBytes()
    guard renderer.errors.isEmpty else { throw RenderError.message("GPU frame failed: \(renderer.errors.joined(separator: "; "))") }
    let required = Set(["shop", "doorway", "car entered", "crossing yield", "district outbound", "u-turn", "district return", "car exited", "shop return"])
    guard route.finished && required.isSubset(of: route.visited) else { throw RenderError.message("Route incomplete; visited \(route.visited.sorted())") }
    if inspectDir != nil && captures.count != captureNames.count + 6 { throw RenderError.message("Missing milestone, weather, or interaction captures") }
    let pixels: Any = checkPixels ? try renderer.pixelEvidence(color) : NSNull()
    return ["frames": samples.count, "milestones": route.visited.sorted(), "cpu_frame_ms_including_slot_wait": stats(samples), "gpu_command_ms": stats(renderer.gpuMilliseconds), "gpu_errors": renderer.errors, "elapsed_ms_including_drain": elapsed, "memory_samples": memory, "resident_before_lap_bytes": memoryBefore as Any? ?? NSNull(), "resident_after_drain_bytes": memoryAfter as Any? ?? NSNull(), "pixel_evidence": pixels, "captures": captures, "static_cache": renderer.cacheInfo, "cells": ["unique_visual": visited.count, "unique_collision": collision.count, "peak_visual_resident": maxVisual, "peak_collision_resident": maxCollision, "end_visual_resident": world.visualCells.count, "end_collision_resident": world.collisionCells.count], "end_state": ["x": world.playerX, "z": world.playerZ, "in_car": world.inCar, "wetness": world.wetness]]
}
final class PlayView: MTKView {
    var world = DistrictWorld(); var renderer: DistrictRenderer!; var keys = Set<UInt16>(); var rain = false; var enter = false
    var last = ProcessInfo.processInfo.systemUptime
    var cameraControl = CameraControl()
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        keys.insert(event.keyCode)
        if !event.isARepeat && event.keyCode == 14 { enter = true }
        if !event.isARepeat && event.keyCode == 15 { rain.toggle() }
        if !event.isARepeat && event.keyCode == 8 { cameraControl.mode = (cameraControl.mode + 1) % 3; renderer.resetCamera() }
    }
    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }
    override func draw(_ dirtyRect: NSRect) {
        let now = ProcessInfo.processInfo.systemUptime, dt = Float(min(now - last, 0.05)); last = now
        if keys.contains(123) { cameraControl.orbit -= dt }
        if keys.contains(124) { cameraControl.orbit += dt }
        var i = DistrictInput(); i.enterExit = enter; enter = false; i.rain = rain ? 1 : 0
        let forward: Float = (keys.contains(13) ? 1 : 0) - (keys.contains(1) ? 1 : 0)
        let right: Float = (keys.contains(2) ? 1 : 0) - (keys.contains(0) ? 1 : 0)
        if world.inCar { i.throttle = forward; i.steer = right } else { i.moveZ = forward; i.moveX = right }
        world.update(dt: dt, input: i)
        guard let drawable = currentDrawable, let depth = depthStencilTexture else { return }
        do { try renderer.render(world: world, color: drawable.texture, depthTexture: depth, drawable: drawable, cameraControl: cameraControl) }
        catch { fputs("Render error: \(error)\n", stderr); NSApp.terminate(nil) }
    }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
func play(device: MTLDevice) throws {
    let renderer = try DistrictRenderer(device: device, collectMetrics: false)
    let app = NSApplication.shared, delegate = AppDelegate(); app.delegate = delegate; app.setActivationPolicy(.regular)
    let rect = NSRect(x: 0, y: 0, width: 1280, height: 720)
    let view = PlayView(frame: rect, device: device); view.renderer = renderer; view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; view.preferredFramesPerSecond = 60
    let observer = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: app, queue: .main) { [weak view] _ in view?.keys.removeAll(); view?.enter = false }
    defer { NotificationCenter.default.removeObserver(observer) }
    let window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    window.title = "Native District | WASD, E enter/exit, R rain, C camera, arrows orbit"; window.contentView = view; window.center(); window.makeKeyAndOrderFront(nil); window.makeFirstResponder(view); app.activate(ignoringOtherApps: true); app.run()
    renderer.drain()
}
let args = Array(CommandLine.arguments.dropFirst())
if args.isEmpty || args == ["--help"] { print(usage); exit(0) }
let mode = args[0]
if !["--play", "--verify", "--benchmark", "--inspect"].contains(mode) || (mode == "--inspect" ? args.count != 2 : args.count != 1) { fputs(usage + "\n", stderr); exit(2) }
var inspectDir: URL?
if mode == "--inspect" {
    guard args[1].hasPrefix("/"), !FileManager.default.fileExists(atPath: args[1]) else { fputs("Inspection directory must be a new absolute path\n", stderr); exit(2) }
    inspectDir = URL(fileURLWithPath: args[1], isDirectory: true)
}
guard let device = MTLCreateSystemDefaultDevice() else { fputs("Metal device unavailable\n", stderr); exit(1) }
do {
    if mode == "--play" { try play(device: device) }
    else {
        let app = NSApplication.shared
        if app.activationPolicy() != .prohibited { _ = app.setActivationPolicy(.prohibited) }
        guard app.activationPolicy() == .prohibited && !app.isActive && app.windows.isEmpty else { throw RenderError.message("Offscreen mode requires prohibited activation and no windows") }
        let initStart = ProcessInfo.processInfo.systemUptime, renderer = try DistrictRenderer(device: device)
        let initMS = (ProcessInfo.processInfo.systemUptime - initStart) * 1000
        if let dir = inspectDir {
            guard mkdir(dir.path, 0o700) == 0 else { throw RenderError.message("Could not exclusively create inspection directory: \(String(cString: strerror(errno)))") }
        }
        let initial = try replay(renderer, width: 1280, height: 720, checkPixels: mode == "--verify", inspectDir: inspectDir)
        let warm: [String: Any]? = mode == "--inspect" ? nil : try replay(renderer, width: 1280, height: 720, checkPixels: mode == "--verify")
        guard app.activationPolicy() == .prohibited && !app.isActive && app.windows.isEmpty else { throw RenderError.message("Offscreen mode unexpectedly activated or created a window") }
        let coldEnd = initial["resident_after_drain_bytes"] as? UInt64, warmEnd = warm?["resident_after_drain_bytes"] as? UInt64
        let delta: Any = coldEnd.flatMap { c in warmEnd.map { Int64($0) - Int64(c) } } as Any? ?? NSNull()
        let report: [String: Any] = ["mode": mode, "device": device.name, "architecture": "arm64", "chip": sysctlString("machdep.cpu.brand_string") as Any? ?? NSNull(), "physical_memory_bytes": ProcessInfo.processInfo.physicalMemory, "os": ProcessInfo.processInfo.operatingSystemVersionString, "resolution": [1280, 720], "display_fps": NSNull(), "max_frames_in_flight": 3, "pipeline_initialization_ms": initMS, "initial_cold_process_replay": initial, "warm_same_process_replay": warm as Any? ?? NSNull(), "repeated_lap_resident_delta_bytes": delta, "notes": ["CPU time includes world update, dynamic geometry, encoding and frame-slot wait", "GPU time uses Metal command-buffer timestamps; unavailable samples are omitted", "initial replay starts after pipeline creation; not a process launch measurement", "resident delta compares process resident memory after each drained lap, not GPU memory to system RAM", "inspection includes readback and is not a performance measurement", "offscreen render completion is not visual correctness proof"]]
        let json = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]); print(String(decoding: json, as: UTF8.self))
        if !renderer.errors.isEmpty { exit(1) }
    }
} catch { fputs("Native District failed: \(error)\n", stderr); exit(1) }
