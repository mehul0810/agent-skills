// Signal Lock: a native macOS SpriteKit systems sample, not finished game art.
// Pass --verify for a bounded check with no global input.
// Left/Right: move selector. Space: lock. P: pause/resume. R: reset.
import AppKit
import Metal
import SpriteKit

enum Action: String {
    case left = "\u{f702}", right = "\u{f703}", submit = " ", pause = "p", reset = "r"
    var allowsRepeat: Bool { self == .left || self == .right }
}

enum RoundResult: String {
    case ready = "READY", miss = "MISS - TRY AGAIN", locked = "LOCKED"
}

final class SignalScene: SKScene {
    private(set) var selection = 0
    private(set) var gamePaused = false
    private(set) var result = RoundResult.ready
    private let target = 2
    private let status = SKLabelNode(fontNamed: "Menlo-Bold")
    private let selector = SKShapeNode(rectOf: CGSize(width: 110, height: 110), cornerRadius: 8)

    override init(size: CGSize) {
        super.init(size: size)
        backgroundColor = NSColor(calibratedRed: 0.035, green: 0.065, blue: 0.09, alpha: 1)
        let title = label("SIGNAL LOCK", size: 28, y: 330)
        title.fontColor = .white
        addChild(title)
        let objective = label("LOCK THE SIGNAL MARKED TARGET", size: 15, y: 280)
        objective.fontColor = .systemTeal
        addChild(objective)
        let instructions = label("LEFT / RIGHT: SELECT   SPACE: LOCK   P: PAUSE   R: RESET", size: 12, y: 42)
        instructions.fontColor = .lightGray
        addChild(instructions)
        for index in 0..<3 {
            let tile = SKShapeNode(rectOf: CGSize(width: 96, height: 96), cornerRadius: 5)
            tile.position = CGPoint(x: 180 + index * 150, y: 200)
            tile.fillColor = index == target ? NSColor(srgbRed: 0.04, green: 0.36, blue: 0.37, alpha: 1) : .darkGray
            tile.strokeColor = .clear
            addChild(tile)
            let digit = label("\(index + 1)", size: 24, y: 202)
            digit.position.x = tile.position.x
            addChild(digit)
            if index == target {
                let marker = label("TARGET", size: 12, y: 177)
                marker.position.x = tile.position.x
                addChild(marker)
            }
        }
        selector.fillColor = .clear
        selector.strokeColor = .white
        selector.lineWidth = 4
        addChild(selector)
        status.fontSize = 17
        status.position = CGPoint(x: size.width / 2, y: 100)
        addChild(status)
        refresh()
    }
    required init?(coder: NSCoder) { return nil }

    private func label(_ text: String, size: CGFloat, y: CGFloat) -> SKLabelNode {
        let node = SKLabelNode(fontNamed: "Menlo-Bold")
        node.text = text
        node.fontSize = size
        node.position = CGPoint(x: self.size.width / 2, y: y)
        return node
    }
    private func refresh() {
        selector.position = CGPoint(x: 180 + selection * 150, y: 200)
        status.text = gamePaused ? "PAUSED - PRESS P TO RESUME" : result.rawValue
        status.fontColor = result == .locked && !gamePaused ? .systemGreen : .white
    }
    func input(_ action: Action) {
        if (gamePaused || result == .locked) && action != .reset && action != .pause { return }
        switch action {
        case .reset: selection = 0; gamePaused = false; result = .ready
        case .pause: gamePaused.toggle()
        case .left: selection = max(0, selection - 1); result = .ready
        case .right: selection = min(2, selection + 1); result = .ready
        case .submit: result = selection == target ? .locked : .miss
        }
        refresh()
    }
}

@discardableResult
func dispatch(_ event: NSEvent, to game: SignalScene) -> Bool {
    guard event.modifierFlags.intersection([.command, .control]).isEmpty,
          let key = event.charactersIgnoringModifiers?.lowercased(),
          let action = Action(rawValue: key) else { return false }
    if !event.isARepeat || action.allowsRepeat { game.input(action) }
    return true
}

final class GameView: SKView {
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        if let game = scene as? SignalScene, dispatch(event, to: game) { return }
        super.keyDown(with: event)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let args = Array(CommandLine.arguments.dropFirst())
guard args == ["--verify"] || args == ["--play"] || args.isEmpty else {
    fputs("Use --verify (background) or --play (interactive).\n", stderr); exit(2)
}
let app = NSApplication.shared
let verifying = args == ["--verify"]
if verifying {
    if app.activationPolicy() != .prohibited { _ = app.setActivationPolicy(.prohibited) }
    guard app.activationPolicy() == .prohibited, !app.isActive, app.windows.isEmpty else {
        fputs("FAIL: background policy unavailable\n", stderr); exit(1)
    }
}
let scene = SignalScene(size: CGSize(width: 660, height: 400))
scene.scaleMode = .aspectFit
if verifying {
    guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else {
        fputs("FAIL: Metal graphics device unavailable\n", stderr); exit(1)
    }
    let renderer = SKRenderer(device: gpu)
    renderer.scene = scene
    let width = 660, height = 400
    let config = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
        width: width, height: height, mipmapped: false)
    config.storageMode = .shared
    config.usage = .renderTarget
    guard let texture = gpu.makeTexture(descriptor: config) else { exit(1) }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    var time: TimeInterval = 0
    func pixels() -> [UInt8]? {
        guard let command = queue.makeCommandBuffer(), app.windows.isEmpty, !app.isActive else { return nil }
        time += 1.0 / 60
        renderer.update(atTime: time)
        renderer.render(withViewport: CGRect(origin: .zero, size: scene.size),
                        commandBuffer: command, renderPassDescriptor: pass)
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else { return nil }
        var image = [UInt8](repeating: 0, count: width * height * 4)
        image.withUnsafeMutableBytes { bytes in
            texture.getBytes(bytes.baseAddress!, bytesPerRow: width * 4,
                             from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return image
    }
    func changedPixels(_ a: [UInt8], _ b: [UInt8]) -> Int {
        stride(from: 0, to: a.count, by: 4).reduce(0) { count, i in
            let changed = (0..<3).contains { abs(Int(a[i + $0]) - Int(b[i + $0])) > 16 }
            return count + (changed ? 1 : 0)
        }
    }
    func send(_ characters: String, _ code: UInt16, repeating: Bool = false) -> Bool {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: repeating, keyCode: code) else { return false }
        return dispatch(event, to: scene)
    }
    func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { fputs("FAIL: \(message)\n", stderr); exit(1) }
    }
    check(app.activationPolicy() == .prohibited, "test can activate the application")
    guard let initial = pixels(), !initial.isEmpty else {
        fputs("FAIL: SpriteKit renderer unavailable\n", stderr); exit(1)
    }
    check(send(" ", 49, repeating: true) && scene.result == .ready, "repeated submit must be ignored")
    check(send(" ", 49), "construct miss event")
    check(scene.result == .miss, "miss")
    guard let miss = pixels() else { fputs("FAIL: miss render unavailable\n", stderr); exit(1) }
    check(changedPixels(initial, miss) > 20, "miss render did not change")
    check(send("p", 35), "construct pause event")
    check(scene.gamePaused, "pause")
    check(send("p", 35, repeating: true) && scene.gamePaused, "repeated pause must be ignored")
    check(send("p", 8, repeating: true) && scene.gamePaused, "repeat must follow the action on other key layouts")
    check(send("r", 15, repeating: true) && scene.gamePaused && scene.result == .miss, "repeated reset must be ignored")
    check(send("\u{f703}", 124), "construct right event")
    check(scene.selection == 0, "input changed position while paused")
    check(send("p", 35), "construct resume event")
    check(send("\u{f703}", 124) && send("\u{f703}", 124, repeating: true), "construct movement events")
    check(scene.selection == 2, "movement")
    check(send(" ", 49), "construct lock event")
    check(scene.result == .locked, "success")
    guard let success = pixels() else { fputs("FAIL: success render unavailable\n", stderr); exit(1) }
    check(changedPixels(success, miss) > 20, "success render did not change")
    check(send("r", 15), "construct reset event")
    check(scene.selection == 0 && scene.result == .ready && !scene.gamePaused, "reset")
    guard let reset = pixels() else { fputs("FAIL: reset render unavailable\n", stderr); exit(1) }
    check(changedPixels(reset, initial) <= 8, "reset render differs from initial scene")
    check(send(" ", 49) && scene.result == .miss, "repeat")
    check(app.windows.isEmpty && !app.isActive, "test left background mode")
    print("PASS: windowless SKRenderer, synthetic action dispatch, one-shot repeat suppression, arrow repeat, miss, pause/resume, success, reset, replay, and distinct SpriteKit scene pixels")
    exit(0)
}

let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
let view = GameView(frame: CGRect(x: 0, y: 0, width: 660, height: 400))
let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
window.title = "Signal Lock - Systems Sample"
window.contentView = view
view.presentScene(scene)
window.makeFirstResponder(view)
window.center()
window.makeKeyAndOrderFront(nil)
if #available(macOS 14, *) { app.activate() }
app.run()
