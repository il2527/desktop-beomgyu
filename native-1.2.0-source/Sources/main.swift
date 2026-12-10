import AppKit
import UniformTypeIdentifiers
import WebKit

final class ChatBubblePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class SpriteWebView: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class CompanionView: NSView, WKNavigationDelegate {
    var renderer: SpriteWebView?
    var rendererReady = false
    var rendering = false
    func installRenderer() {
        let web = SpriteWebView(frame: NSRect(x: 6, y: 8, width: bounds.width-12, height: bounds.height-64))
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        addSubview(web)
        renderer = web
        let folder = Bundle.main.resourceURL!.appendingPathComponent("interface")
        web.loadFileURL(folder.appendingPathComponent("sprite.html"), allowingReadAccessTo: folder)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { rendererReady = true }
    func updateRenderer() {
        guard let owner, let renderer, rendererReady, !rendering else { return }
        renderer.frame = NSRect(x: 6, y: 8, width: bounds.width-12, height: max(20, bounds.height-(owner.isHugging ? 118 : 64)))
        let state: [String: Any] = ["moving": owner.isWalking, "running": owner.shouldRun, "hug": owner.isHugging, "celebrate": owner.celebrating, "face": owner.direction, "distance": owner.walkDistance, "hugFrame": owner.hugFrame]
        guard let data = try? JSONSerialization.data(withJSONObject: state), let json = String(data: data, encoding: .utf8) else { return }
        rendering = true
        renderer.evaluateJavaScript("window.renderCompanion && window.renderCompanion(\(json))") { [weak self] _, _ in self?.rendering = false }
    }
    weak var owner: Companion?
    var dragStart: NSPoint?
    var draggedCharacter = false
    var wasMovingAtClick = false
    var doubleClicked = false
    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        guard let owner else { return }
        if renderer == nil, let picture = owner.images[owner.celebrating ? "celebrate" : "standing"] {
            picture.draw(in: NSRect(x: 6, y: 8, width: bounds.width-12, height: bounds.height-64))
        }
        if let file = owner.pending.first {
            let icon = NSWorkspace.shared.icon(forFile: file.path)
            icon.draw(in: NSRect(x: bounds.midX+(owner.direction < 0 ? -49 : 15), y: bounds.height*0.43, width: 34, height: 34))
        }
        if owner.celebrating {
            ("✦  ✨  ✦" as NSString).draw(at: NSPoint(x: bounds.midX-40, y: bounds.height-66), withAttributes: [.font: NSFont.systemFont(ofSize: 19)])
        }
        let message = owner.message as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.labelColor]
        if owner.isHugging {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let textRect = NSRect(x: 18, y: bounds.height-106, width: bounds.width-36, height: 88)
            let bubble = NSBezierPath(roundedRect: textRect.insetBy(dx: -8, dy: -5), xRadius: 16, yRadius: 16)
            NSColor.windowBackgroundColor.withAlphaComponent(0.97).setFill(); bubble.fill()
            message.draw(in: textRect, withAttributes: [.font: NSFont.systemFont(ofSize: 16, weight: .medium), .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph])
            return
        }
        let textSize = message.size(withAttributes: attributes)
        let bubbleWidth = min(bounds.width-4, textSize.width+20)
        let bubble = NSRect(x: (bounds.width-bubbleWidth)/2, y: bounds.height-34, width: bubbleWidth, height: 25)
        NSColor.windowBackgroundColor.withAlphaComponent(0.96).setFill()
        NSBezierPath(roundedRect: bubble, xRadius: 12, yRadius: 12).fill()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.alignment = .center
        var bubbleAttributes = attributes
        bubbleAttributes[.paragraphStyle] = paragraph
        message.draw(in: NSRect(x: bubble.minX+6, y: bubble.minY+5, width: bubble.width-12, height: 16), withAttributes: bubbleAttributes)
    }
    override func mouseDown(with event: NSEvent) {
        if owner?.pending.isEmpty == false { return }
        wasMovingAtClick = owner?.wander != nil
        owner?.pauseWander()
        draggedCharacter = false
        doubleClicked = event.clickCount == 2
        dragStart = NSEvent.mouseLocation
        if doubleClicked { owner?.celebrate() }
    }
    override func mouseDragged(with event: NSEvent) {
        guard owner?.pending.isEmpty != false, let window, let previous = dragStart else { return }
        let current = NSEvent.mouseLocation
        if hypot(current.x-previous.x, current.y-previous.y) > 2 { draggedCharacter = true }
        window.setFrameOrigin(NSPoint(x: window.frame.minX+current.x-previous.x, y: window.frame.minY+current.y-previous.y))
        dragStart = current
        owner?.positionChat()
    }
    override func mouseUp(with event: NSEvent) {
        dragStart = nil
        if !draggedCharacter && !doubleClicked && owner?.pending.isEmpty != false {
            if owner?.controlWindow?.isVisible == true { owner?.hideChat(resume: true) }
            else { owner?.showControls(resumeMovement: wasMovingAtClick) }
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let menu = owner?.makeMenu() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard owner?.pending.isEmpty != false else { return [] }
        owner?.pauseWander()
        owner?.say("Drop to send to Trash")
        return .move
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { owner?.say("Right-click for actions") }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        owner?.receive(urls)
        return true
    }
}

final class Companion: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    var controlWindow: NSWindow?
    var controlWeb: WKWebView?
    var paceMultiplier: CGFloat = 1
    var resumeAfterChat = false
    var thought: Timer?
    var thoughtReveal: Timer?
    @objc func openChat() { showControls(resumeMovement: wander != nil) }
    func showControls(resumeMovement: Bool = false) {
        guard pending.isEmpty else { return }
        if controlWindow?.isVisible == true { return }
        resumeAfterChat = resumeMovement
        pauseWander()
        thoughtReveal?.invalidate()
        say("I'm listening · click to close")
        if controlWindow == nil {
            let panel = ChatBubblePanel(contentRect: NSRect(x: 0, y: 0, width: 330, height: 440), styleMask: [.borderless], backing: .buffered, defer: false)
            panel.title = "Beomgyu chat · 1.2.0"
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1); panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let config = WKWebViewConfiguration()
            config.userContentController.add(self, name: "companion")
            let web = WKWebView(frame: panel.contentView!.bounds, configuration: config)
            web.autoresizingMask = [.width, .height]
            web.setValue(false, forKey: "drawsBackground")
            web.navigationDelegate = self
            panel.contentView = web; controlWindow = panel; controlWeb = web
            let folder = Bundle.main.resourceURL!.appendingPathComponent("interface")
            web.loadFileURL(folder.appendingPathComponent("bubble.html"), allowingReadAccessTo: folder)
        }
        positionChat()
        controlWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func positionChat() {
        guard let panel = controlWindow, let area = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        let width = min(330, area.width-24), height = min(440, area.height-24)
        let right = window.frame.maxX+8
        let x = right+width <= area.maxX-8 ? right : window.frame.minX-width-8
        let y = window.frame.midY-height*0.48
        panel.setFrame(NSRect(x: min(max(x, area.minX+8), area.maxX-width-8), y: min(max(y, area.minY+8), area.maxY-height-8), width: width, height: height), display: true)
    }
    func hideChat(resume: Bool = false) {
        controlWindow?.orderOut(nil)
        let restart = resume && resumeAfterChat
        resumeAfterChat = false
        if restart { if isRunning { run() } else { walk() } }
        else { say("Click me to chat") }
    }
    func scheduleThought() {
        thought?.invalidate()
        thought = Timer.scheduledTimer(withTimeInterval: Double.random(in: 75...140), repeats: false) { [weak self] _ in
            guard let self else { return }
            defer { self.scheduleThought() }
            guard self.pending.isEmpty, self.controlWindow?.isVisible != true, self.wander == nil, !self.isHugging, !self.celebrating else { return }
            self.say("…")
            self.thoughtReveal = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
                guard let self, self.controlWindow?.isVisible != true, self.pending.isEmpty, self.wander == nil, !self.isHugging, !self.celebrating else { return }
                self.say(["Want some company?", "A little break?", "I'm right here."].randomElement()!)
            }
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        decisionHandler(url.isFileURL || url.scheme == "about" ? .allow : .cancel)
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.webView === controlWeb, message.frameInfo.isMainFrame,
              let url = message.frameInfo.request.url, url.isFileURL,
              let folder = Bundle.main.resourceURL?.appendingPathComponent("interface").standardizedFileURL.path,
              url.standardizedFileURL.path.hasPrefix(folder + "/"),
              let body = message.body as? [String: Any], let kind = body["kind"] as? String else { return }
        if kind == "close" { hideChat(resume: true); return }
        if kind == "pace", let n = body["value"] as? Double { paceMultiplier = CGFloat(min(180, max(50, n)) / 100); return }
        guard pending.isEmpty else { return }
        if kind == "undo" { undoTrash(); return }
        guard let value = body["value"] as? String else { return }
        if kind == "size" {
            if isHugging { finishHug() }
            switch value { case "tiny": makeTiny(); case "large": makeLarge(); default: makeSmall() }
        } else if kind == "action" {
            switch value {
            case "stand": resumeAfterChat = false; sit()
            case "walk": hideChat(); walk()
            case "run": hideChat(); run()
            case "celebrate": resumeAfterChat = false; celebrate()
            case "hug": resumeAfterChat = false; if !isHugging { toggleHug() }
            case "trash": hideChat(); chooseFilesToTrash()
            default: break
            }
        }
    }
    var window: NSPanel!
    var view: CompanionView!
    var statusItem: NSStatusItem!
    var images: [String: NSImage] = [:]
    var mode = "standing"
    var isHugging = false
    var hugFrames: [NSImage] = []
    var hugDelays: [Double] = []
    var hugFrame = 0
    var hugElapsed: Double = 0
    var sizeBeforeHug: NSSize?
    struct HugFrame: Decodable { let src: String; let delay: Double }
    var phase: CGFloat = 0
    var walkDistance: CGFloat = 0
    var lastTick = ProcessInfo.processInfo.systemUptime
    var frameDelta: CGFloat = 1.0/60
    var currentSpeed: CGFloat = 0
    var facing: CGFloat = 1
    var isRunning = false
    var shouldRun: Bool { isRunning || !pending.isEmpty }
    var travelSpeed: CGFloat { pending.isEmpty ? (shouldRun ? 155 : 62) * paceMultiplier : 180 }
    var isWalking = false
    var celebrating = false
    var animation: Timer?
    var pending: [URL] = []
    var bin: NSPanel?
    var destination = NSPoint.zero
    var arrival: (() -> Void)?
    var message = "Right-click for actions"
    var wander: Timer?
    var reset: Timer?
    var focus: Timer?
    var lastTrashed: [(original: URL, trashed: URL)] = []
    var direction: CGFloat = 1
    var wanderTarget: NSPoint?
    var circleCenter: NSPoint?
    var circleRadius: CGFloat = 0
    var circleAngle: CGFloat = 0
    var circleRemaining: CGFloat = 0
    var circleSign: CGFloat = 1
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Updating the app must not leave an older companion running beside it.
        for old in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "local.desktop.beomgyu") where old.processIdentifier != ProcessInfo.processInfo.processIdentifier { old.terminate() }
        for name in ["standing", "walk-right", "celebrate", "run-0", "run-1"] {
            guard let image = NSImage(contentsOf: Bundle.main.resourceURL!.appendingPathComponent("beomgyu-\(name).png")) else { NSApp.terminate(nil); return }
            images[name] = image
        }
        do {
            let folder = Bundle.main.resourceURL!.appendingPathComponent("hug-frames")
            let data = try Data(contentsOf: folder.appendingPathComponent("frames.json"))
            let entries = try JSONDecoder().decode([HugFrame].self, from: data)
            for entry in entries {
                let name = URL(fileURLWithPath: entry.src).lastPathComponent
                guard let frame = NSImage(contentsOf: folder.appendingPathComponent(name)) else { throw NSError(domain: "Missing hug frame", code: 1) }
                hugFrames.append(frame); hugDelays.append(entry.delay/1000)
            }
        } catch { NSApp.terminate(nil); return }
        window = NSPanel(contentRect: NSRect(x: 100, y: 90, width: 145, height: 210), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        view = CompanionView(frame: NSRect(x: 0, y: 0, width: 145, height: 210))
        view.owner = self
        window.contentView = view
        view.installRenderer()
        window.orderFrontRegardless()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "✦ BG"
        statusItem.menu = makeMenu()
        if let saved = UserDefaults.standard.array(forKey: "trashHistory") as? [[String]] {
            lastTrashed = saved.compactMap { $0.count == 2 ? (URL(fileURLWithPath: $0[0]), URL(fileURLWithPath: $0[1])) : nil }
        }
        animation = Timer(timeInterval: 1.0/60, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            self.frameDelta = CGFloat(min(max(now-self.lastTick, 0), 0.05))
            self.lastTick = now
            self.phase += self.frameDelta*6.6
            if self.isHugging && !self.hugFrames.isEmpty {
                self.hugElapsed += Double(self.frameDelta)
                while self.hugElapsed >= self.hugDelays[self.hugFrame] {
                    self.hugElapsed -= self.hugDelays[self.hugFrame]
                    self.hugFrame = (self.hugFrame+1)%self.hugFrames.count
                }
            }
            let targetSpeed: CGFloat = self.isWalking ? self.travelSpeed : 0
            let acceleration: CGFloat = self.shouldRun ? 500 : 260
            let change = acceleration*self.frameDelta
            self.currentSpeed += min(max(targetSpeed-self.currentSpeed, -change), change)
            self.facing += (self.direction-self.facing)*min(1, self.frameDelta*14)
            if !self.pending.isEmpty { self.deliveryStep() }
            else if self.wander != nil { self.wanderStep() }
            self.view.updateRenderer()
            self.view.needsDisplay = true
        }
        RunLoop.main.add(animation!, forMode: .common)
        let mainMenu = NSMenu()
        let appItem = NSMenuItem(); mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        let chatItem = NSMenuItem(title: "Chat with Beomgyu", action: #selector(openChat), keyEquivalent: "\r")
        chatItem.target = self; appMenu.addItem(chatItem)
        let quitItem = NSMenuItem(title: "Quit Beomgyu", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self; appMenu.addItem(quitItem)
        appItem.submenu = appMenu; NSApp.mainMenu = mainMenu
        showControls()
        scheduleThought()
    }
    func say(_ text: String) { message = text; view.needsDisplay = true }
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let actions: [(String, Selector)] = [
            ("Chat bubble · 1.2.0", #selector(openChat)),
            ("Show / hide Beomgyu", #selector(toggleVisibility)),
            ("Stand here", #selector(sit)),
            ("Celebrate!", #selector(celebrate)),
            (isHugging ? "Finish hug" : "Need a hug? ♡", #selector(toggleHug)),
            (wander == nil ? "Start wandering" : "Stop wandering", #selector(toggleWander)),
            ("Walk around", #selector(walk)),
            ("Run!", #selector(run)),
            ("Move files to Trash…", #selector(chooseFilesToTrash)),
            ("Undo Trash deliveries", #selector(undoTrash)),
            ("Tiny", #selector(makeTiny)),
            ("Small", #selector(makeSmall)),
            ("Large", #selector(makeLarge)),
            ("Quit", #selector(quit))]
        for (title, action) in actions {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            if action == #selector(walk) { item.state = isRunning ? .off : .on }
            if action == #selector(run) { item.state = isRunning ? .on : .off }
            if !pending.isEmpty && action != #selector(quit) { item.isEnabled = false }
            if action == #selector(undoTrash) { item.isEnabled = !lastTrashed.isEmpty }
            menu.addItem(item)
        }
        let paceItem = NSMenuItem(title: "Movement speed", action: nil, keyEquivalent: "")
        let paceMenu = NSMenu()
        for percentage in [50, 100, 150, 180] {
            let item = NSMenuItem(title: "\(percentage)%", action: #selector(changePace(_:)), keyEquivalent: "")
            item.target = self; item.tag = percentage
            item.state = abs(paceMultiplier*100-CGFloat(percentage)) < 1 ? .on : .off
            paceMenu.addItem(item)
        }
        paceItem.submenu = paceMenu
        menu.insertItem(paceItem, at: 1)
        menu.autoenablesItems = false
        return menu
    }
    @objc func changePace(_ sender: NSMenuItem) { paceMultiplier = CGFloat(sender.tag)/100; refreshMenu() }
    func refreshMenu() { statusItem.menu = makeMenu() }
    func pauseWander() { wander?.invalidate(); wander = nil; wanderTarget = nil; circleCenter = nil; isWalking = false; if statusItem != nil { refreshMenu() } }
    @objc func toggleVisibility() { if window.isVisible { window.orderOut(nil); controlWindow?.orderOut(nil) } else { window.orderFrontRegardless() } }
    @objc func sit() { finishHug(); pauseWander(); reset?.invalidate(); celebrating = false; say("Keeping you company") }
    @objc func cozy() { sit() }
    func finishHug() {
        guard isHugging else { return }
        isHugging = false
        if let size = sizeBeforeHug { setSize(size) }
        sizeBeforeHug = nil
        refreshMenu()
    }
    @objc func toggleHug() {
        guard pending.isEmpty else { return }
        if isHugging { finishHug(); say("Keeping you company"); return }
        pauseWander(); reset?.invalidate(); celebrating = false
        sizeBeforeHug = window.frame.size
        isHugging = true; hugFrame = 0; hugElapsed = 0
        let area = (window.screen ?? NSScreen.main)?.visibleFrame
        setSize(NSSize(width: min(320, area?.width ?? 320), height: min(460, area?.height ?? 460)))
        say("Feel upset? Feel tired? Do not worry I will always be on your side")
        refreshMenu()
    }
    @objc func celebrate() {
        finishHug(); pauseWander(); reset?.invalidate(); celebrating = true; say("You did it! ✦")
        reset = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.celebrating = false
            self.say(self.lastTrashed.isEmpty ? "Right-click for actions" : "Delivered ✓ · Click to Undo")
        }
    }
    @objc func walk() {
        if controlWindow?.isVisible == true { hideChat() }
        finishHug(); reset?.invalidate(); celebrating = false
        isRunning = false
        if wander == nil { toggleWander() }
        say("A brisk little walk")
        refreshMenu()
    }
    @objc func run() {
        if controlWindow?.isVisible == true { hideChat() }
        finishHug(); reset?.invalidate(); celebrating = false
        isRunning = true
        if wander == nil { toggleWander() }
        say("Catch me! ✦")
        refreshMenu()
    }
    @objc func toggleWander() {
        if wander != nil { pauseWander(); say("I'll stay here"); return }
        finishHug(); celebrating = false; isWalking = true; say("A little stroll")
        // A marker for the enabled state; movement shares the render clock.
        wander = Timer(timeInterval: 60, repeats: false) { _ in }
        refreshMenu()
    }
    func wanderStep() {
            guard let screen = self.window.screen ?? NSScreen.main else { return }
            let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
            let minX = area.minX, maxX = max(minX, area.maxX-self.window.frame.width)
            let minY = area.minY, maxY = max(minY, area.maxY-self.window.frame.height)
            let current = self.window.frame.origin
            if wanderTarget == nil || hypot(wanderTarget!.x-current.x, wanderTarget!.y-current.y) < max(24, currentSpeed*frameDelta*2) {
                let diagonal = hypot(maxX-minX, maxY-minY)
                var candidates = (0..<12).map { _ in NSPoint(x: CGFloat.random(in: minX...maxX), y: CGFloat.random(in: minY...maxY)) }
                candidates.sort { hypot($0.x-current.x, $0.y-current.y) > hypot($1.x-current.x, $1.y-current.y) }
                let far = candidates.filter { hypot($0.x-current.x, $0.y-current.y) > diagonal*0.45 }
                wanderTarget = far.randomElement() ?? candidates.first
            }
            guard let target = self.wanderTarget else { return }
            let dx = target.x-current.x, dy = target.y-current.y
            let distance = hypot(dx, dy)
            if distance < 2 {
                self.wanderTarget = nil
                return
            }
            let approachSpeed = self.currentSpeed
            let step = min(distance, approachSpeed*self.frameDelta)
            if abs(dx) > 0.1 { self.direction = dx < 0 ? -1 : 1 }
            self.walkDistance += step
            self.window.setFrameOrigin(NSPoint(x: min(max(current.x+dx/distance*step, minX), maxX),
                                              y: min(max(current.y+dy/distance*step, minY), maxY)))
    }
    @objc func makeTiny() { setSize(NSSize(width: 120, height: 175)) }
    @objc func makeSmall() { setSize(NSSize(width: 145, height: 210)) }
    @objc func makeLarge() { setSize(NSSize(width: 220, height: 310)) }
    func setSize(_ size: NSSize) {
        var rect = window.frame
        rect.size = size
        if let area = window.screen?.visibleFrame {
            rect.origin.x = min(max(rect.minX, area.minX), max(area.minX, area.maxX-size.width))
            rect.origin.y = min(max(rect.minY, area.minY), max(area.minY, area.maxY-size.height))
        }
        window.setFrame(rect, display: true)
        view.frame = NSRect(origin: .zero, size: size)
        wanderTarget = nil
        circleCenter = nil
        positionChat()
    }
    @objc func startFocus() {
        focus?.invalidate(); sit(); say("Focus time · 25 minutes")
        focus = Timer.scheduledTimer(withTimeInterval: 25*60, repeats: false) { [weak self] _ in
            self?.cozy(); self?.say("Nice work. Stretch break?"); NSSound.beep()
        }
    }
    @objc func chooseFilesToTrash() {
        guard pending.isEmpty else { return }
        pauseWander()
        let picker = NSOpenPanel()
        picker.title = "Choose items for Beomgyu to carry to Trash"
        picker.prompt = "Choose items"
        picker.canChooseFiles = true
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        if picker.runModal() == .OK { receive(picker.urls) }
    }
    @objc func demo() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Beomgyu-demo-\(UUID().uuidString.prefix(6)).txt")
        do { try "A disposable sample for Beomgyu's Trash helper. Undo brings it back.".write(to: url, atomically: true, encoding: .utf8); receive([url]) }
        catch { showError(error.localizedDescription) }
    }
    func receive(_ urls: [URL]) {
        guard pending.isEmpty else { return }
        finishHug(); pauseWander()

        let alert = NSAlert()
        alert.messageText = "Move \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) items") to Trash?"
        alert.informativeText = "Beomgyu will move these items to the Mac Trash. You can restore them with Undo last Trash action."
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { say("Keeping that safe"); return }
        pending = urls
        reset?.invalidate(); celebrating = false; isWalking = true
        let screen = window.screen ?? NSScreen.main!
        let area = screen.visibleFrame
        let target = NSRect(x: area.maxX-92, y: area.minY+6, width: 80, height: 80)
        bin = NSPanel(contentRect: target, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        bin?.isOpaque = false; bin?.backgroundColor = .clear; bin?.level = .floating
        bin?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let label = NSTextField(labelWithString: "🗑\nTrash")
        label.alignment = .center; label.font = .systemFont(ofSize: 24)
        label.frame = NSRect(x: 0, y: 0, width: 80, height: 80)
        bin?.contentView?.addSubview(label); bin?.orderFrontRegardless()
        destination = NSPoint(x: target.minX-window.frame.width+30, y: area.minY+8)
        say("Running with \(urls.count) item\(urls.count == 1 ? "" : "s")…")
        refreshMenu()
    }
    func deliveryStep() {
        let current = window.frame.origin
        let dx = destination.x-current.x, dy = destination.y-current.y
        let distance = hypot(dx, dy)
        if abs(dx) > 0.5 { direction = dx < 0 ? -1 : 1 }
        let step = min(distance, currentSpeed*frameDelta)
        walkDistance += step
        if distance <= step {
            window.setFrameOrigin(destination)
            let urls = pending; pending = []; isWalking = false
            bin?.orderOut(nil); bin = nil
            completeDelivery(urls)
            return
        }
        window.setFrameOrigin(NSPoint(x: current.x+dx/distance*step, y: current.y+dy/distance*step))
    }
    func saveHistory() {
        UserDefaults.standard.set(lastTrashed.map { [$0.original.path, $0.trashed.path] }, forKey: "trashHistory")
    }
    func completeDelivery(_ urls: [URL]) {
        var failures: [String] = []
        for url in urls {
            do {
                var destination: NSURL?
                try FileManager.default.trashItem(at: url, resultingItemURL: &destination)
                if let destination { lastTrashed.append((url, destination as URL)) }
            } catch { failures.append("\(url.lastPathComponent): \(error.localizedDescription)") }
        }
        if failures.isEmpty { celebrate(); say("Delivered to Trash ✓") }
        else { showError(failures.joined(separator: "\n")) }
        saveHistory(); refreshMenu()
    }
    @objc func undoTrash() {
        var remaining: [(original: URL, trashed: URL)] = []
        for item in lastTrashed {
            do { try FileManager.default.moveItem(at: item.trashed, to: item.original) }
            catch { remaining.append(item); showError(error.localizedDescription) }
        }
        lastTrashed = remaining
        saveHistory()
        say(remaining.isEmpty ? "Your files are back ✓" : "Some files couldn't be restored")
        refreshMenu()
    }
    func showError(_ message: String) { let alert = NSAlert(); alert.messageText = "Couldn't complete that"; alert.informativeText = message; alert.runModal() }
    @objc func quit() {
        if !pending.isEmpty { pending = []; bin?.orderOut(nil) }
        NSApp.terminate(nil)
    }
}
let app = NSApplication.shared
let companion = Companion()
app.delegate = companion
app.setActivationPolicy(.accessory)
app.run()
