import AppKit
import QuartzCore

/// A clear window that floats above everything and lets every click through.
final class OverlayWindow: NSPanel {
    let art = ArtView()
    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        ignoresMouseEvents = true; hidesOnDeactivate = false; isReleasedWhenClosed = false
        animationBehavior = .none
        level = NSWindow.Level(Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        contentView = art
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
}

final class ArtView: NSView {
    var shapes: [Shape] = [] { didSet { needsDisplay = true } }
    var box = CGRect.zero
    var scale: CGFloat = 1
    override var isOpaque: Bool { false }
    override func draw(_ dirty: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -box.minX, y: -box.minY)
        ctx.draw(shapes)
    }
}

final class Overlay: NSObject {
    private let cat = OverlayWindow(), marker = OverlayWindow()
    let hider = PointerHider()
    let engine = Engine(at: NSEvent.mouseLocation)
    private var prefs = Prefs()
    private var link: CADisplayLink?
    private var linkScreen: NSScreen?
    private var monitors: [Any] = []
    private var clicks = 0, scroll: CGFloat = 0
    private var lastTime = 0.0, lastDraw = 0.0, lastCheck = 0.0
    private var lastPointer = CGPoint(x: -9999, y: 0), lastPressed = false
    private(set) var running = false
    private var relaxed = false, lastSeen = CGPoint.zero, lastActive = 0.0
    /// Replaced by the live check, so measurements don't depend on the real mouse.
    var pointerSource: () -> CGPoint = { NSEvent.mouseLocation }
    var ignoresRealInput = false

    func apply(_ p: Prefs) {
        prefs = p
        engine.scale = p.size; engine.moves = p.moves
        let sharing: NSWindow.SharingType = p.hideFromCapture ? .none : .readOnly
        for (w, box, scale) in [(cat, CatArt.bounds, CGFloat(p.size)), (marker, Marker.bounds, CGFloat(p.markerSize))] {
            w.sharingType = sharing
            w.art.box = box; w.art.scale = scale
            w.setContentSize(CGSize(width: ceil(box.width * scale), height: ceil(box.height * scale)))
        }
        guard p.enabled else { stop(); return }
        start()
        if p.mode == .pointerOnly { cat.orderOut(nil) } else { cat.orderFrontRegardless() }
        if p.effectiveMarker == .none { marker.orderOut(nil) } else { marker.orderFrontRegardless() }
        if p.mode == .companion { hider.show() } else { hider.hide() }
        drawMarker()
        lastPointer.x = -9999; lastDraw = 0
    }

    private func start() {
        guard !running else { return }
        running = true
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .scrollWheel]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in self?.note($0) }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] in self?.note($0); return $0 }) { monitors.append(m) }
        attachLink()
    }

    func stop() {
        hider.show()
        guard running else { return }
        running = false
        link?.invalidate(); link = nil; linkScreen = nil
        monitors.forEach(NSEvent.removeMonitor); monitors = []
        cat.orderOut(nil); marker.orderOut(nil)
    }

    private func note(_ e: NSEvent) {
        if ignoresRealInput { return }
        if e.type == .scrollWheel { scroll += e.hasPreciseScrollingDeltas ? e.scrollingDeltaY * 0.4 : e.scrollingDeltaY * 4 } else { clicks += 1 }
    }

    /// Follow the refresh rate of whichever display the pointer is on.
    private func attachLink() {
        let p = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) ?? NSScreen.main, screen != linkScreen || link == nil else { return }
        link?.invalidate()
        linkScreen = screen
        link = screen.displayLink(target: self, selector: #selector(step(_:)))
        relaxed = false
        link?.add(to: .main, forMode: .common)
    }

    private func drawMarker() {
        marker.art.shapes = prefs.effectiveMarker.draw(color: prefs.markerColor, pressed: lastPressed)
    }

    @objc private func step(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastTime == 0 ? 1.0 / 60 : now - lastTime
        lastTime = now
        let p = pointerSource(), down = !ignoresRealInput && NSEvent.pressedMouseButtons & 1 != 0

        if p != lastPointer {
            lastPointer = p
            if prefs.effectiveMarker != .none {
                let s = prefs.markerSize
                marker.setFrameOrigin(pt(p.x + Marker.bounds.minX * s, p.y + Marker.bounds.minY * s))
            }
        }
        if down != lastPressed { lastPressed = down; drawMarker() }

        if now - lastCheck > 0.25 {
            lastCheck = now
            if prefs.mode != .companion { hider.keepHidden() }
            attachLink()
        }
        let input = PointerInput(pointer: p, down: down, clicks: clicks, scroll: scroll)
        clicks = 0; scroll = 0
        // Once the pointer has been still for a while, poll for movement less often too.
        if p != lastSeen || down || input.scroll != 0 || input.clicks > 0 { lastSeen = p; lastActive = now }
        let rest = now - lastActive > 1.5
        if rest != relaxed {
            relaxed = rest
            link.preferredFrameRateRange = rest ? CAFrameRateRange(minimum: 24, maximum: 40, preferred: 30) : .default
        }
        guard prefs.mode != .pointerOnly else { return }

        let before = engine.pos
        engine.tick(input, dt: dt, bounds: linkScreen?.frame ?? .infinite)
        if engine.pos != before || lastDraw == 0 {
            let s = prefs.size
            cat.setFrameOrigin(pt(engine.pos.x + CatArt.bounds.minX * s, engine.pos.y + CatArt.bounds.minY * s))
        }
        // Drawing is the expensive part, so quiet poses are drawn less often.
        let settled = engine.frame.poseTime > 0.5
        let rate: Double
        switch engine.frame.pose {
        case .nap where settled: rate = 12
        case .sit where settled: rate = 15
        case .groom where settled: rate = 24
        default: rate = 60
        }
        if now - lastDraw >= 1 / rate - 0.002 {
            lastDraw = now
            cat.art.shapes = CatArt.draw(engine.frame, prefs.look)
        }
    }
}
