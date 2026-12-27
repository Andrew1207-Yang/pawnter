import AppKit
import SwiftUI

extension Tool {
    /// Drives the behaviour engine with scripted input on a simulated clock.
    static func selfTest() -> Int32 {
        var failures = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { failures += 1 }; print((ok ? "ok    " : "FAIL  ") + what) }
        let screen = CGRect(x: 0, y: 0, width: 1500, height: 950)
        var reach = CGRect.null
        var seen = Set<Pose>(), cues: [Cue] = []
        func make(_ at: CGPoint = pt(700, 500)) -> Engine { let e = Engine(at: at); e.onCue = { cues.append($0) }; return e }
        func run(_ e: Engine, _ seconds: Double, _ f: (Double) -> PointerInput) {
            var t = 0.0
            while t < seconds {
                e.tick(f(t), dt: 1 / 60, bounds: screen); t += 1 / 60
                seen.insert(e.frame.pose)
                for s in CatArt.draw(e.frame, Look(outline: .glow)) { reach = reach.union(s.path.boundingBoxOfPath.insetBy(dx: -s.width / 2, dy: -s.width / 2)) }
            }
        }
        let e = make()
        run(e, 0.5) { _ in PointerInput(pointer: pt(700, 500)) }
        check(e.frame.pose == .sit, "sits at rest")
        run(e, 0.3) { PointerInput(pointer: pt(700 + $0 * 1500, 500)) }
        check(e.frame.pose == .walk && e.frame.facing == 1, "walks right after the pointer")
        run(e, 1.5) { _ in PointerInput(pointer: pt(1150, 500)) }
        check(e.frame.pose == .sit && abs(e.pos.x - 1112) < 12 && abs(e.pos.y - 466) < 12, "stops beside the pointer")
        run(e, 1.5) { _ in PointerInput(pointer: pt(300, 700)) }
        check(e.frame.facing == -1 && abs(e.pos.x - 338) < 12, "turns round and walks left")
        e.tick(PointerInput(pointer: pt(300, 700), clicks: 1), dt: 1 / 60, bounds: screen)
        check(e.frame.pose == .swat && cues.contains(.pat), "swats on a tap shorter than one frame")
        run(e, 0.6) { _ in PointerInput(pointer: pt(300, 700)) }
        check(e.frame.pose == .sit, "sits again after a swat")
        run(e, 0.5) { PointerInput(pointer: pt(300 + $0 * 600, 700), down: true) }
        check(e.frame.pose == .hang && hypot(e.pos.x - 595, e.pos.y + 100 - 700) < 45, "hangs from the pointer while dragging")
        run(e, 1) { _ in PointerInput(pointer: pt(600, 700)) }
        check(e.frame.pose == .sit, "lets go on release")
        run(e, 0.3) { _ in PointerInput(pointer: pt(600, 700), scroll: 6) }
        check(e.frame.pose == .roll, "rolls on scroll")
        run(e, 1) { _ in PointerInput(pointer: pt(600, 700)) }
        run(e, 0.9) { PointerInput(pointer: pt(600 + sin($0 * 28) * 150, 700)) }
        check(e.frame.pose == .dizzy, "gets dizzy when shaken")
        run(e, 4) { _ in PointerInput(pointer: pt(600, 700)) }
        check(e.frame.pose != .dizzy, "recovers from dizzy")
        run(e, 20) { _ in PointerInput(pointer: pt(600, 700)) }
        check(e.frame.pose == .nap && seen.contains(.groom), "washes, then naps when left alone")
        cues = []
        run(e, 0.2) { PointerInput(pointer: pt(600 + $0 * 500, 700)) }
        check(e.frame.pose != .nap && cues.contains(.meow), "wakes with a meow")
        run(e, 2) { _ in PointerInput(pointer: pt(2, 1)) }
        check(e.pos.x >= 0 && e.pos.y >= 0, "stays on screen in a corner")
        let q = make()
        q.moves = Moves(swat: false, roll: false, hang: false, dizzy: false, groom: false, nap: false); seen = []
        run(q, 1) { PointerInput(pointer: pt(700 + sin($0 * 28) * 150, 500), down: $0 > 0.5, scroll: 5) }
        run(q, 30) { _ in PointerInput(pointer: pt(700, 500)) }
        check(seen.isSubset(of: [.sit, .walk]), "switched-off moves never happen")
        check(seen.count > 0 && CatArt.bounds.contains(reach), "no pose is cut off by its window (\(reach.integral))")
        for (name, s) in [("meow", Sounds.meowSamples(pitch: 1)), ("pat", Sounds.patSamples())] {
            let peak = s.map(abs).max()!, tail = abs(s.last!)
            check(peak < 0.75 && peak > 0.3 && tail < 0.02 && s.allSatisfy(\.isFinite) && (try? AVAudioPlayerCheck(Sounds.wav(s))) == true, "\(name) sound is clean and playable")
        }
        let p = Prefs(); let round = try? JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(p))
        check(round == p, "settings save and load")
        print("\(checks - failures)/\(checks) passed")
        return failures == 0 ? 0 : 1
    }

    /// Runs the real overlay for a few seconds and asks macOS what happened. Needs no permissions.
    static func liveCheck(_ dir: String) -> Int32 {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let overlay = Overlay(), hider = overlay.hider
        func wait(_ s: Double) {
            let end = Date().addingTimeInterval(s)
            while Date() < end { RunLoop.main.run(until: min(end, Date().addingTimeInterval(0.02))) }
        }
        func save(_ v: NSView, _ name: String) {
            guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: rep)
            if v.window is OverlayWindow == false, let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                // The window's own background is not part of the view, so paint it behind.
                NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
                v.effectiveAppearance.performAsCurrentDrawingAppearance { NSColor.windowBackgroundColor.setFill(); v.bounds.fill(using: .destinationOver) }
                NSGraphicsContext.restoreGraphicsState()
            }
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        func windows() -> [String] {
            let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            return all.filter { $0[kCGWindowOwnerPID as String] as? Int32 == getpid() }.map { "layer \($0[kCGWindowLayer as String] ?? "?") \(($0[kCGWindowBounds as String] as? [String: Any]).map { "\($0["X"]!),\($0["Y"]!) \($0["Width"]!)x\($0["Height"]!)" } ?? "")" }
        }
        func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
        print("front app is another app: \(!NSApp.isActive); pointer visible at start: \(hider.isVisible)")
        var p = Prefs()
        overlay.apply(p); wait(1)
        print("cat mode: pointer visible = \(hider.isVisible); pointer at \(NSEvent.mouseLocation); cat pose \(overlay.engine.frame.pose); windows \(windows())")
        let home = pt(700, 500), start = Date()
        overlay.ignoresRealInput = true
        func measure(_ name: String, settle: Double, _ f: @escaping () -> CGPoint) {
            overlay.pointerSource = f; wait(settle)
            let c0 = cpu(); wait(3); print(String(format: "CPU %@: %.1f%% of one core (pose %@)", name, (cpu() - c0) / 3 * 100, "\(overlay.engine.frame.pose)"))
        }
        p.moves.groom = false; p.moves.napDelay = 8; overlay.apply(p)
        measure("moving", settle: 0.3) { let t = Date().timeIntervalSince(start); return pt(700 + 300 * CGFloat(sin(t * 1.5)), 500 + 150 * CGFloat(cos(t * 1.1))) }
        measure("sitting", settle: 3.5) { home }
        measure("napping", settle: 3) { home }
        for (i, w) in app.windows.enumerated() where w is OverlayWindow { save(w.contentView!, "overlay\(i)") }
        p.mode = .companion; overlay.apply(p); wait(0.8)
        print("beside mode: pointer visible = \(hider.isVisible); windows \(windows().count)")
        p.mode = .pointerOnly; overlay.apply(p); wait(0.8)
        print("pointer-only: pointer visible = \(hider.isVisible); windows \(windows().count)")
        p.enabled = false; overlay.apply(p); wait(0.8)
        print("off: pointer visible = \(hider.isVisible); windows \(windows().count)")
        let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: .shared) {}))
        w.setFrameOrigin(pt(-5000, -5000)); w.orderFrontRegardless()
        for (name, look) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] { w.appearance = NSAppearance(named: look); wait(0.7); save(w.contentView!, "settings-\(name)") }
        return 0
    }
}

import AVFoundation
private func AVAudioPlayerCheck(_ d: Data) throws -> Bool { try AVAudioPlayer(data: d).duration > 0.05 }
