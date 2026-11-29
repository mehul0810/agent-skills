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

final class GameView: SKView {
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .control]).isEmpty,
              let game = scene as? SignalScene,
              let key = event.charactersIgnoringModifiers?.lowercased(),
              let action = Action(rawValue: key) else {
            super.keyDown(with: event)
            return
        }
        if !event.isARepeat || action.allowsRepeat { game.input(action) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let verifying = CommandLine.arguments.contains("--verify")
if verifying && MTLCreateSystemDefaultDevice() == nil {
    fputs("FAIL: Metal graphics device unavailable\n", stderr)
    exit(1)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
let scene = SignalScene(size: CGSize(width: 660, height: 400))
scene.scaleMode = .aspectFit
let view = GameView(frame: CGRect(x: 0, y: 0, width: 660, height: 400))
let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
window.title = "Signal Lock - Systems Sample"
window.contentView = view
view.presentScene(scene)
window.makeFirstResponder(view)

if verifying {
    // Render the actual scene through SpriteKit; reject unavailable or unchanged output.
    func pixels() -> [UInt8]? {
        guard let texture = view.texture(from: scene, crop: CGRect(origin: .zero, size: scene.size)),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        // Normalize snapshots to the same pixel layout; provider rows may have padding.
        let width = 330, height = 200
        var image = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = image.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(texture.cgImage(), in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? image : nil
    }
    func changedPixels(_ a: [UInt8], _ b: [UInt8]) -> Int {
        stride(from: 0, to: a.count, by: 4).reduce(0) { count, i in
            let changed = (0..<3).contains { abs(Int(a[i + $0]) - Int(b[i + $0])) > 16 }
            return count + (changed ? 1 : 0)
        }
    }
    func send(_ characters: String, _ code: UInt16, repeating: Bool = false) -> Bool {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: repeating, keyCode: code) else { return false }
        window.sendEvent(event)
        return true
    }
    func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { fputs("FAIL: \(message)\n", stderr); exit(1) }
    }
    check(window.firstResponder === view, "view is not the window's first responder")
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
    print("PASS: window key dispatch, one-shot repeat suppression, arrow repeat, miss, pause/resume, success, reset, replay, and distinct SpriteKit scene pixels")
    exit(0)
}

app.setActivationPolicy(.regular)
window.center()
window.makeKeyAndOrderFront(nil)
if #available(macOS 14, *) { app.activate() }
app.run()
