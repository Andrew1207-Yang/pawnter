import CoreGraphics
import Foundation

enum Pose: String, CaseIterable { case sit, walk, swat, groom, roll, hang, dizzy, nap }
enum OutlineStyle: String, Codable, CaseIterable, Identifiable {
    case ink, glow, none
    var id: String { rawValue }
    var label: String { ["ink": "Ink", "glow": "Ink + light edge", "none": "None"][rawValue]! }
}
enum Accessory: String, Codable, CaseIterable, Identifiable {
    case bandana, bell, none
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Look: Hashable {
    var coat: Coat = Coat.all[0]
    var outline: OutlineStyle = .ink
    var accessory: Accessory = .bandana
    var accessoryColor = RGBA(0x2E9C92)
}

/// Everything that changes from frame to frame.
struct Frame {
    var pose: Pose = .sit
    var time: Double = 0          // free-running clock, drives breathing, tail and blinks
    var poseTime: Double = 0      // seconds since the pose began
    var stride: Double = 0        // walk cycle, 1 = one full cycle
    var speed: Double = 0         // 0 walk … 1 run
    var facing: CGFloat = 1
    var lean: CGFloat = 0
    var target = CGPoint(x: 38, y: 34)  // the pointer, in cat units, already mirrored to face right
    var swat: CGFloat = 0         // 0 … 1, how far the paw is out
    var spin: CGFloat = 0
    var swing: CGFloat = 0
    var fall: CGFloat = 1         // dizzy: 0 upright … 1 on its side
    var meow: CGFloat = 0
}

/// Pawnter's own cat. Units: about 66 tall when sitting, feet at y = 0, facing right.
enum CatArt {
    /// Area any pose can reach, in cat units.
    static let bounds = CGRect(x: -112, y: -26, width: 224, height: 166)
    /// Height of the paws above the feet when hanging from the pointer.
    static let hangHeight: CGFloat = 100

    static func draw(_ f: Frame, _ look: Look) -> [Shape] {
        let c = Canvas(ink: look.coat.ink, inkWidth: look.outline == .none ? 0 : 1.7,
                       halo: look.outline == .glow ? RGBA(0xFFFDF7) : nil)
        let rig = Rig(c: c, f: f, look: look, coat: look.coat)
        // A quick squash when the pose changes hides the cut between poses.
        let pop = 1 - 0.13 * CGFloat(exp(-f.poseTime * 14) * cos(f.poseTime * 26))
        let squash = f.pose == .hang || f.pose == .roll ? 1 : pop
        c.with(CGAffineTransform(scaleX: f.facing * (2 - squash), y: squash)) {
            switch f.pose {
            case .walk: rig.walk()
            case .sit: rig.sit()
            case .swat: rig.sit(raised: rig.swatPaw())
            case .groom: rig.groom()
            case .roll: rig.roll()
            case .hang: rig.hang()
            case .dizzy: rig.dizzy()
            case .nap: rig.nap()
            }
        }
        return c.drawing
    }

    static func head(_ look: Look) -> [Shape] {
        let c = Canvas(ink: look.coat.ink, inkWidth: 1.7)
        Rig(c: c, f: Frame(), look: look, coat: look.coat).head(at: .zero)
        return c.drawing
    }
}

private enum Eyes { case open, closed, happy, spiral }

private struct Rig {
    let c: Canvas, f: Frame, look: Look, coat: Coat
    let pink = RGBA(0xF29A9B)

    var legColor: RGBA { coat.pattern == .points ? coat.accent : coat.base }
    var tailColor: RGBA { coat.pattern == .points ? coat.accent : coat.base }
    var hasSocks: Bool { [.tuxedo, .calico, .tabby].contains(coat.pattern) }

    // MARK: Pieces

    func leg(_ a: CGPoint, _ k: CGPoint, _ b: CGPoint, far: Bool = false, width: CGFloat = 8.4) -> Part {
        let shade = coat.ink
        let col = far ? legColor.mixed(shade, 0.16) : legColor
        var deco: [Shape] = []
        if hasSocks {
            // The last stretch of the limb, in the light colour.
            let u: CGFloat = 0.72
            let ak = pt(a.x + (k.x - a.x) * u, a.y + (k.y - a.y) * u), kb = pt(k.x + (b.x - k.x) * u, k.y + (b.y - k.y) * u)
            let m = pt(ak.x + (kb.x - ak.x) * u, ak.y + (kb.y - ak.y) * u)
            deco = [Shape(path: bend(m, kb, b), stroke: far ? coat.light.mixed(shade, 0.14) : coat.light, width: width)]
        }
        return Part(path: bend(a, k, b), line: width, color: col, deco: deco)
    }

    func tail(_ start: CGPoint, angle: CGFloat, curl: CGFloat, length: CGFloat = 40, sway: CGFloat = 0.5, rate: Double = 2.2) -> Part {
        let n = 26
        var pts = [start], a = angle
        for i in 0..<n {
            let s = CGFloat(i) / CGFloat(n)
            a += curl / CGFloat(n) + sway * CGFloat(sin(f.time * rate - Double(s) * 3.4)) * s / CGFloat(n) * 3
            let l = pts.last!
            pts.append(pt(l.x + cos(a) * length / CGFloat(n), l.y + sin(a) * length / CGFloat(n)))
        }
        let w: CGFloat = 7.6
        var deco: [Shape] = []
        switch coat.pattern {
        case .tabby:
            for i in stride(from: 8, to: 20, by: 5) {
                deco.append(Shape(path: segment(Array(pts[i...(i + 2)])), stroke: coat.accent, width: w, butt: true))
            }
            deco.append(Shape(path: segment(Array(pts[22...])), stroke: coat.accent, width: w))
        case .tuxedo: deco.append(Shape(path: segment(Array(pts[21...])), stroke: coat.light, width: w))
        case .calico:
            deco.append(Shape(path: segment(Array(pts[8...16])), stroke: coat.accent, width: w, butt: true))
            deco.append(Shape(path: segment(Array(pts[20...])), stroke: coat.accent2, width: w))
        default: break
        }
        return Part(path: segment(pts), line: w, color: tailColor, deco: deco)
    }

    /// Stripes or patches across a body, clipped to its outline.
    func markings(_ body: CGPath, box: CGRect, belly: CGPath?) -> [Shape] {
        var out: [Shape] = []
        if let belly, coat.pattern != .points { out.append(Shape(path: belly, fill: coat.light, clip: body)) }
        switch coat.pattern {
        case .tabby:
            for u in [0.16, 0.38, 0.60] as [CGFloat] {
                let x = box.minX + box.width * u
                out.append(Shape(path: bend(pt(x, box.maxY + 2), pt(x - 3.5, box.maxY - box.height * 0.2), pt(x - 1, box.maxY - box.height * 0.42)),
                                 stroke: coat.accent, width: 3.6, clip: body))
            }
        case .calico:
            out.append(Shape(path: oval(box.minX + box.width * 0.28, box.maxY - 3, box.width * 0.24, box.height * 0.36), fill: coat.accent, clip: body))
            out.append(Shape(path: oval(box.minX + box.width * 0.70, box.maxY - 1, box.width * 0.15, box.height * 0.26), fill: coat.accent2, clip: body))
        default: break
        }
        return out
    }

    func neckwear(_ x: CGFloat, _ y: CGFloat, width w: CGFloat = 13, tilt: CGFloat = 0) {
        guard look.accessory != .none else { return }
        let col = look.accessoryColor
        c.with(.at(x, y, angle: tilt)) {
            let band = bend(pt(-w, 2), pt(0, -5), pt(w, 2))
            if look.accessory == .bandana {
                let cloth = CGMutablePath()
                cloth.move(to: pt(-w * 0.8, 0)); cloth.addQuadCurve(to: pt(w * 0.85, 0), control: pt(0, -5))
                cloth.addQuadCurve(to: pt(2, -13), control: pt(w * 0.6, -8)); cloth.addQuadCurve(to: pt(-w * 0.8, 0), control: pt(-w * 0.5, -8))
                let dots = [pt(-3, -5), pt(4, -5.4), pt(1, -9)].map { Shape(path: oval($0.x, $0.y, 0.95, 0.95), fill: RGBA(0xFFFFFF, 0.9)) }
                c.group([Part(path: cloth, color: col, deco: dots), Part(path: band, line: 3.6, color: col)])
            } else {
                c.group([Part(path: band, line: 3.6, color: col)])
                c.group([Part(path: oval(1, -5.4, 3.6, 3.6), color: RGBA(0xF6C945))])
                c.line(segment([pt(1, -6.2), pt(1, -8)]), RGBA(0x6B4A12), 1.2)
            }
        }
    }

    func head(at p: CGPoint, tilt: CGFloat = 0, eyes: Eyes = .open, scale: CGFloat = 1, turn: CGFloat = 3, whiskers: Bool = true) {
        c.with(.at(p.x, p.y, scale: scale, angle: tilt)) {
            let skull = CGMutablePath()
            skull.move(to: pt(0, 15.5))
            skull.addCurve(to: pt(22, -4), control1: pt(13, 16), control2: pt(21, 7.5))
            skull.addCurve(to: pt(0, -16), control1: pt(22.8, -13), control2: pt(11, -16))
            skull.addCurve(to: pt(-22, -4), control1: pt(-11, -16), control2: pt(-22.8, -13))
            skull.addCurve(to: pt(0, 15.5), control1: pt(-21, 7.5), control2: pt(-13, 16))
            skull.closeSubpath()

            // Ears, with an occasional twitch.
            let cycle = f.time.truncatingRemainder(dividingBy: 5.3)
            let twitch = cycle < 0.3 ? CGFloat(sin(cycle / 0.3 * .pi * 2)) * 0.16 : 0
            func ear(_ side: CGFloat) -> Part {
                var t = CGAffineTransform(scaleX: side, y: 1).concatenating(.rotation(side > 0 ? twitch : 0, around: pt(12 * side, 8)))
                let outer = roundedTriangle(pt(4.5, 12), pt(18.5, 27), pt(20.5, 3), 2.8).copy(using: &t)!
                let inner = roundedTriangle(pt(9, 12), pt(17, 22), pt(18, 6), 1.8).copy(using: &t)!
                var col = coat.base
                if coat.pattern == .points { col = coat.accent }
                if coat.pattern == .calico { col = side < 0 ? coat.accent : coat.accent2 }
                return Part(path: outer, color: col, deco: [Shape(path: inner, fill: pink.mixed(col, coat.faceIsDark ? 0.45 : 0.12))])
            }

            var deco: [Shape] = []
            func mark(_ p: CGPath, _ col: RGBA) { deco.append(Shape(path: p, fill: col, clip: skull)) }
            func stripe(_ p: CGPath, _ w: CGFloat = 2.7) { deco.append(Shape(path: p, stroke: coat.accent, width: w, clip: skull)) }
            switch coat.pattern {
            case .tabby:
                stripe(segment([pt(turn, 17), pt(turn, 9.5)])); stripe(segment([pt(turn - 5.6, 16.5), pt(turn - 4.6, 11)])); stripe(segment([pt(turn + 5.6, 16.5), pt(turn + 4.6, 11)]))
                for s in [-1, 1] as [CGFloat] {
                    stripe(bend(pt(23 * s, 1), pt(19 * s, 0.5), pt(17.5 * s, -1)), 2.3); stripe(bend(pt(23 * s, -5), pt(20 * s, -5), pt(18.5 * s, -6)), 2.3)
                }
                mark(oval(turn, -11, 11, 7.5), coat.light)
            case .tuxedo:
                let blaze = CGMutablePath()
                blaze.move(to: pt(turn, 12)); blaze.addQuadCurve(to: pt(turn + 14, -17), control: pt(turn + 2.5, -3))
                blaze.addLine(to: pt(turn - 14, -17)); blaze.addQuadCurve(to: pt(turn, 12), control: pt(turn - 2.5, -3))
                mark(blaze, coat.light)
            case .calico:
                mark(oval(-14, 11, 13, 11), coat.accent); mark(oval(18, 13, 10, 8.5), coat.accent2)
            case .points: mark(oval(turn, -5, 14.5, 11.5), coat.accent)
            case .solid: mark(oval(turn, -10.5, 9.5, 6), coat.light)
            }
            c.group([ear(-1), ear(1), Part(path: skull, color: coat.base, deco: deco)])

            for s in [-1, 1] as [CGFloat] { c.fill(oval(turn + 14 * s, -6, 3.4, 2.2), pink.alpha(0.42)) }

            // Eyes
            let ex: CGFloat = 9.4, ey: CGFloat = 0.6
            let line = coat.faceLine
            for s in [-1, 1] as [CGFloat] {
                let x = turn + ex * s
                switch eyes {
                case .open:
                    let b = f.time.truncatingRemainder(dividingBy: 4.1)
                    let lid = b < 0.16 ? max(0.08, abs(CGFloat(b / 0.16) * 2 - 1)) : 1
                    let d = hypot(f.target.x - p.x, f.target.y - p.y)
                    let lx = d > 1 ? (f.target.x - p.x) / d * 1.5 : 0, ly = d > 1 ? (f.target.y - p.y) / d * 1.3 : 0
                    if lid < 0.3 { c.line(bend(pt(x - 4, ey), pt(x, ey - 2), pt(x + 4, ey)), line, 1.8); break }
                    c.fill(oval(x, ey, 5.5, 6.1 * lid), coat.ink)
                    c.fill(oval(x, ey, 4.5, 5.1 * lid), coat.eye)
                    c.fill(oval(x + lx, ey + ly * lid, 2.9, 4.0 * lid), RGBA(0x1B1418))
                    c.fill(oval(x + lx + 1.1, ey + ly * lid + 1.7 * lid, 1.25, 1.25 * lid), RGBA(0xFFFFFF))
                case .closed: c.line(bend(pt(x - 4.2, ey - 0.4), pt(x, ey - 4.4), pt(x + 4.2, ey - 0.4)), line, 1.8)
                case .happy: c.line(bend(pt(x - 4.2, ey - 1.6), pt(x, ey + 4.4), pt(x + 4.2, ey - 1.6)), line, 1.8)
                case .spiral:
                    c.fill(oval(x, ey, 5.8, 5.8), RGBA(0xFFFFFF))
                    let spin = f.time * 7
                    c.line(segment((0...30).map { i in
                        let u = Double(i) / 30, a = u * 4.2 * .pi + spin
                        return pt(x + CGFloat(cos(a) * u * 4.7), ey + CGFloat(sin(a) * u * 4.7))
                    }), RGBA(0x2A1A1F), 1.2)
                }
            }

            // Nose, mouth and whiskers
            let mouthLine = coat.pattern == .tuxedo ? RGBA(0x2A2430) : line
            if f.meow > 0.05 {
                c.fill(oval(turn, -10, 3.4, 1 + 3.4 * f.meow), RGBA(0x5A2430)); c.fill(oval(turn, -11 - f.meow, 2.1, 1.6 * f.meow), pink)
            } else {
                c.line(bend(pt(turn, -7), pt(turn - 0.6, -10.2), pt(turn - 4, -9.4)), mouthLine, 1.3)
                c.line(bend(pt(turn, -7), pt(turn + 0.6, -10.2), pt(turn + 4, -9.4)), mouthLine, 1.3)
            }
            let nose = CGMutablePath()
            nose.move(to: pt(turn - 2.5, -4.4)); nose.addQuadCurve(to: pt(turn + 2.5, -4.4), control: pt(turn, -3.6))
            nose.addQuadCurve(to: pt(turn, -7.4), control: pt(turn + 2, -6.8)); nose.addQuadCurve(to: pt(turn - 2.5, -4.4), control: pt(turn - 2, -6.8))
            c.fill(nose, RGBA(0xE8787C))
            if whiskers {
                for s in [-1, 1] as [CGFloat] {
                    c.line(bend(pt(turn + 14.5 * s, -8), pt(21 * s, -7), pt(27.5 * s, -5)), line, 0.95)
                    c.line(bend(pt(turn + 14 * s, -10.2), pt(20 * s, -11), pt(26.5 * s, -11.5)), line, 0.95)
                }
            }
        }
    }

    func pads(_ p: CGPoint, scale: CGFloat = 1) {
        c.with(.at(p.x, p.y, scale: scale)) {
            c.fill(oval(0, -0.9, 2.1, 1.6), pink)
            for (x, y) in [(-2.5, 1.2), (0, 2.4), (2.5, 1.2)] as [(CGFloat, CGFloat)] { c.fill(oval(x, y, 0.95, 1.05), pink) }
        }
    }

    // MARK: Poses

    func walk() {
        let run = CGFloat(f.speed)
        func foot(_ hip: CGPoint, _ offset: Double, far: Bool) -> Part {
            let a = (f.stride + offset) * 2 * .pi
            let reach = 7.5 + 7 * run
            let foot = pt(hip.x + CGFloat(cos(a)) * reach, 4.2 + max(0, CGFloat(-sin(a))) * (6 + 4 * run))
            return leg(hip, pt((hip.x + foot.x) / 2 + (hip.x < 0 ? -2.5 : 2), 11), foot, far: far)
        }
        // Diagonal pairs when walking, front and back pairs when running.
        let o: [Double] = run > 0.55 ? [0, 0.08, 0.5, 0.58] : [0, 0.5, 0.25, 0.75]
        let bob = CGFloat(sin(f.stride * 4 * .pi)) * (1.1 + 1.6 * run)
        c.with(.rotation(f.lean, around: pt(0, 18))) {
            c.group([foot(pt(-12, 17), o[1], far: true), foot(pt(15, 17), o[3], far: true)])
            let box = CGRect(x: -25 - 2 * run, y: 13 + bob, width: 47 + 4 * run, height: 24 - 1.5 * run)
            let body = CGPath(roundedRect: box, cornerWidth: 11, cornerHeight: 11, transform: nil)
            c.group([
                tail(pt(box.minX + 5, box.maxY - 7), angle: 2.75 + 0.3 * run, curl: -1.6 + 1.7 * run, sway: 0.75, rate: 6),
                foot(pt(-17, 17), o[0], far: false), foot(pt(10, 17), o[2], far: false),
                Part(path: body, color: coat.base, deco: markings(body, box: box, belly: oval(box.midX, box.minY, box.width * 0.42, 6))),
            ])
            neckwear(16 + run * 3, 29 + bob, width: 12, tilt: 0.3)
            head(at: pt(21 + 4 * run, 42 + bob * 0.6 - 3 * run), tilt: -0.04 + CGFloat(sin(f.stride * 4 * .pi)) * 0.03)
        }
    }

    func sit(raised: CGPoint? = nil, eyes: Eyes = .open, headAt: CGPoint? = nil, headTilt: CGFloat? = nil, pawOverHead: Bool = false, tailSway: CGFloat = 0.8) {
        let breath = CGFloat(sin(f.time * 2.1)) * 0.5
        let body = CGMutablePath()
        body.move(to: pt(-1, 39))
        body.addCurve(to: pt(-20, 9), control1: pt(-10, 34), control2: pt(-19.5 - breath, 22))
        body.addCurve(to: pt(-9, 0.6), control1: pt(-20.4, 3), control2: pt(-16, 0.6))
        body.addLine(to: pt(12, 0.6))
        body.addCurve(to: pt(12, 39), control1: pt(17 + breath, 12), control2: pt(18, 28))
        body.closeSubpath()
        c.group([tail(pt(-15, 6), angle: 3.0, curl: -2.0, length: 38, sway: tailSway)])
        if raised == nil { c.group([leg(pt(12, 24), pt(14.5, 14), pt(14, 4.2), far: true)]) }
        c.group([
            Part(path: body, color: coat.base, deco: markings(body, box: CGRect(x: -21, y: 0, width: 34, height: 40), belly: oval(12, 21, 8, 13))),
            leg(pt(6, 24), pt(8.5, 14), pt(7.5, 4.2)),
        ])
        // Haunch
        c.line(bend(pt(-11, 18.5), pt(2.5, 18), pt(0.5, 5)), coat.ink.alpha(0.75), 1.5)
        c.group([leg(pt(-7, 4.2), pt(-4, 4.2), pt(-1, 4.2), width: 7.4)])
        neckwear(6, 34, width: 12)

        let paw = { (p: CGPoint) in
            c.group([leg(pt(12, 25), pt((12 + p.x) / 2 + 3, (25 + p.y) / 2 - 5), p)])
        }
        if let raised, !pawOverHead { paw(raised) }
        head(at: headAt ?? pt(5, 48 + breath * 0.6), tilt: headTilt ?? CGFloat(sin(f.time * 0.7)) * 0.05, eyes: eyes)
        if let raised {
            if pawOverHead { paw(raised) } else { pads(raised) }
        }
    }

    func swatPaw() -> CGPoint {
        // Reach from the shoulder towards the pointer.
        let from = pt(12, 25)
        let dx = max(f.target.x - from.x, 6), dy = f.target.y - from.y
        let d = max(hypot(dx, dy), 1), reach = min(d, 31)
        let hit = pt(from.x + dx / d * reach, from.y + dy / d * reach)
        let rest = pt(22, 15)
        let arc = sin(f.swat * .pi) * 5
        return pt(rest.x + (hit.x - rest.x) * f.swat, rest.y + (hit.y - rest.y) * f.swat + arc)
    }

    func groom() {
        let lick = CGFloat(sin(f.time * 9))
        sit(raised: pt(17, 38 + lick * 1.8), eyes: .closed, headAt: pt(4, 47 + lick * 0.8), headTilt: -0.16 + lick * 0.03, pawOverHead: true)
    }

    func nap() {
        let breath = CGFloat(sin(f.time * 1.5))
        let body = CGMutablePath()
        let top = 29 + breath * 1.1
        body.move(to: pt(-29, 11))
        body.addCurve(to: pt(-2, top), control1: pt(-29, 23), control2: pt(-17, top))
        body.addCurve(to: pt(26, 11), control1: pt(14, top), control2: pt(26, 23))
        body.addCurve(to: pt(14, 0.6), control1: pt(26, 4), control2: pt(22, 0.6))
        body.addLine(to: pt(-17, 0.6))
        body.addCurve(to: pt(-29, 11), control1: pt(-25, 0.6), control2: pt(-29, 4))
        c.group([Part(path: body, color: coat.base, deco: markings(body, box: CGRect(x: -29, y: 0, width: 46, height: top), belly: nil))])
        neckwear(12, 9, width: 11, tilt: 0.1)
        head(at: pt(15, 16.5 + breath * 0.5), tilt: -0.1, eyes: .closed)
        let wag = CGFloat(sin(f.time * 0.9)) * 0.5
        // Tail tucked round the front
        let pts = (0...26).map { i -> CGPoint in
            let u = CGFloat(i) / 26
            return pt(-25 + 34 * u, 9 - 5.2 * sin(u * .pi * 0.62) + (u > 0.75 ? (u - 0.75) * 9 * (1 + wag) : 0))
        }
        var deco: [Shape] = []
        if coat.pattern == .tabby || coat.pattern == .tuxedo || coat.pattern == .calico {
            deco = [Shape(path: segment(Array(pts[20...])), stroke: coat.pattern == .tuxedo ? coat.light : coat.accent, width: 7.6)]
        }
        c.group([Part(path: segment(pts), line: 7.6, color: tailColor, deco: deco)])
        for i in 0..<3 {
            let u = CGFloat((f.time * 0.32 + Double(i) / 3).truncatingRemainder(dividingBy: 1))
            let s = 2.6 + u * 3.2, x = 30 + u * 13 + sin(u * 7) * 2, y = 36 + u * 30
            let fade = Double(min(1, u * 5) * min(1, (1 - u) * 3))
            c.with(CGAffineTransform(a: f.facing, b: 0, c: 0, d: 1, tx: x, ty: y)) {   // un-mirror the letter
                let z = segment([pt(-s, s), pt(s, s), pt(-s, -s), pt(s, -s)])
                c.line(z, RGBA(0xFFFFFF, fade), 4.4); c.line(z, RGBA(0x4C5A8A, fade), 2)
            }
        }
    }

    func roll() {
        let r: CGFloat = 24
        c.with(.at(0, r + 1, angle: f.spin)) {
            let body = oval(0, 0, r, r)
            let tailArc = (0...26).map { i -> CGPoint in
                let a = -2.5 + CGFloat(i) / 26 * 2.3
                return pt(cos(a) * (r - 2), sin(a) * (r - 2))
            }
            c.group([Part(path: body, color: coat.base, deco: markings(body, box: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), belly: oval(0, -14, 14, 10)))])
            head(at: pt(0, 5), eyes: .happy, scale: 0.88, turn: 0, whiskers: false)
            c.group([Part(path: segment(tailArc), line: 7.6, color: tailColor,
                          deco: hasSocks ? [Shape(path: segment(Array(tailArc[20...])), stroke: coat.pattern == .tuxedo ? coat.light : coat.accent, width: 7.6)] : [])])
            for s in [-1, 1] as [CGFloat] { c.group([leg(pt(8 * s, -14), pt(7 * s, -13), pt(5.5 * s, -11), width: 7.6)]) }
        }
    }

    func hang() {
        let top = CatArt.hangHeight, lag = -f.swing * 0.5 + CGFloat(sin(f.time * 5)) * 0.06
        c.with(.at(0, top, angle: f.swing)) {
            c.group([leg(pt(-9, -46), pt(-9, -20), pt(-4.5, -2)), leg(pt(9, -46), pt(9, -20), pt(4.5, -2))])
            let body = CGMutablePath()
            body.move(to: pt(-10, -40))
            body.addCurve(to: pt(-13.5, -76), control1: pt(-12, -52), control2: pt(-14, -64))
            body.addCurve(to: pt(13.5, -76), control1: pt(-13, -88), control2: pt(13, -88))
            body.addCurve(to: pt(10, -40), control1: pt(14, -64), control2: pt(12, -52))
            body.closeSubpath()
            c.with(.rotation(lag, around: pt(0, -44))) {
                c.group([tail(pt(0, -80), angle: -1.6 + lag, curl: 1.9, length: 32, sway: 0.7, rate: 4)])
                let kick = CGFloat(sin(f.time * 8)) * 1.6
                c.group([
                    Part(path: body, color: coat.base, deco: markings(body, box: CGRect(x: -14, y: -84, width: 28, height: 40), belly: oval(0, -68, 7.5, 14))),
                    leg(pt(-8, -78), pt(-10, -84), pt(-9 + kick, -91)), leg(pt(8, -78), pt(10, -84), pt(9 + kick, -91)),
                ])
            }
            neckwear(0, -44, width: 12)
            head(at: pt(0, -31), tilt: lag * 0.5, eyes: .open, turn: 0)
        }
    }

    func dizzy() {
        let angle = f.fall * 1.38
        let t = CGAffineTransform.rotation(angle, around: pt(-10, 9)).concatenating(CGAffineTransform(translationX: 0, y: 9 * f.fall))
        c.with(t) { sit(eyes: .spiral, tailSway: 0.3) }
        let h = pt(5, 48).applying(t)
        for i in 0..<4 {
            let a = f.time * 4 + Double(i) * .pi / 2
            let x = h.x + CGFloat(cos(a)) * 27, y = h.y + 27 + CGFloat(sin(a)) * 6
            let star = segment((0..<10).map { k in
                let r: CGFloat = k % 2 == 0 ? 4.6 : 2.1, b = CGFloat(k) * .pi / 5 + CGFloat(a)
                return pt(x + cos(b) * r, y + sin(b) * r)
            }, closed: true)
            c.group([Part(path: star, color: i % 2 == 0 ? RGBA(0xF9CC4C) : RGBA(0xF58F7C))])
        }
    }
}

// MARK: - Click markers

enum Marker: String, Codable, CaseIterable, Identifiable {
    case arrow, paw, dot, none
    var id: String { rawValue }
    var label: String { ["arrow": "Tail arrow", "paw": "Paw print", "dot": "Dot", "none": "None"][rawValue]! }

    /// Units match the cat; the exact click point is always (0, 0).
    static let bounds = CGRect(x: -20, y: -34, width: 54, height: 54)

    func draw(color: RGBA, pressed: Bool) -> [Shape] {
        let ink = color.luminance < 0.25 ? RGBA(0xFFFFFF) : color.mixed(RGBA(0x2A1A1F), 0.86)
        let c = Canvas(ink: ink, inkWidth: 1.4, halo: color.luminance < 0.25 ? nil : RGBA(0xFFFDF7))
        c.haloWidth = 1.1
        let s: CGFloat = pressed ? 0.84 : 1
        c.with(CGAffineTransform(scaleX: s, y: s)) {
            switch self {
            case .none: break
            case .dot:
                c.group([Part(path: oval(0, 0, 4, 4), color: color)])
            case .paw:
                // The main pad is centred on the click point, with a dot marking it.
                let toes = [(-7.0, 4.6), (-2.6, 8.4), (2.6, 8.4), (7.0, 4.6)].map { Part(path: oval($0.0, $0.1, 2.3, 2.9), color: color) }
                let pad = CGMutablePath()
                pad.move(to: pt(0, 4)); pad.addCurve(to: pt(6.2, -3.6), control1: pt(3.4, 4), control2: pt(6.4, -0.2))
                pad.addCurve(to: pt(0, -4.6), control1: pt(5.8, -7), control2: pt(2.6, -4.6))
                pad.addCurve(to: pt(-6.2, -3.6), control1: pt(-2.6, -4.6), control2: pt(-5.8, -7))
                pad.addCurve(to: pt(0, 4), control1: pt(-6.4, -0.2), control2: pt(-3.4, 4))
                c.group(toes + [Part(path: pad, color: color)])
                c.fill(oval(0, 0, 1.3, 1.3), ink)
            case .arrow:
                // An arrowhead whose stem is a curling cat tail.
                let headPath = CGMutablePath()
                headPath.move(to: pt(1.2, -1.2)); headPath.addLine(to: pt(1.6, -18.5))
                headPath.addQuadCurve(to: pt(3.8, -19.4), control: pt(1.7, -21)); headPath.addLine(to: pt(8, -15))
                headPath.addLine(to: pt(14, -14.4)); headPath.addQuadCurve(to: pt(14.8, -12.2), control: pt(16.6, -14.2)); headPath.closeSubpath()
                let tail = CGMutablePath()
                tail.move(to: pt(8, -14)); tail.addCurve(to: pt(18, -26), control1: pt(9, -23), control2: pt(13, -27.5))
                tail.addCurve(to: pt(22.5, -20.5), control1: pt(21.5, -25), control2: pt(23, -23))
                let tip = bend(pt(20.6, -24.2), pt(22.8, -22.6), pt(22.5, -20.5))
                c.group([Part(path: tail, line: 4.2, color: color, deco: [Shape(path: tip, stroke: RGBA(0xFFF6E8), width: 4.2)]),
                         Part(path: headPath, color: color)])
            }
        }
        return c.drawing
    }
}
