import CoreGraphics
import Foundation

struct Moves: Codable, Hashable {
    var swat = true, roll = true, hang = true, dizzy = true, groom = true, nap = true
    var napDelay: Double = 20
}

/// What the pointer did since the last tick. Screen coordinates, y up.
struct PointerInput {
    var pointer: CGPoint
    var down = false
    var clicks = 0            // presses since the last tick, so quick taps are never missed
    var scroll: CGFloat = 0
}

enum Cue { case pat, meow }

/// Decides where the cat is and what it is doing. Knows nothing about windows or
/// real input, so it can be driven by a script (see `Tool.selfTest`).
final class Engine {
    var scale: CGFloat = 1
    var moves = Moves()
    var onCue: (Cue) -> Void = { _ in }
    private(set) var frame = Frame()
    private(set) var pos: CGPoint
    private(set) var idle: Double = 0

    private var facing: CGFloat = 1
    private var last: CGPoint
    private var walking = false
    private var wasDown = false, pressAt = CGPoint.zero, hanging = false
    private var swatClock = 9.0
    private var rollLeft = 0.0, spinSpeed: CGFloat = 0
    private var dizzyClock = -1.0
    private var turnDir: CGFloat = 0, turnFrom: CGFloat = 0, turns: [Double] = []
    private var swingSpeed: CGFloat = 0
    private var meowLeft = 0.0

    static let dizzyLength = 2.8, swatLength = 0.34

    init(at p: CGPoint) { last = p; pos = pt(p.x - 38, p.y - 34) }

    func meow() { meowLeft = 0.55; onCue(.meow) }

    func tick(_ input: PointerInput, dt rawDt: Double, bounds: CGRect) {
        let dt = min(max(rawDt, 0.001), 0.05), k = CGFloat(dt)
        frame.time += dt
        let p = input.pointer
        let moved = pt(p.x - last.x, p.y - last.y)
        last = p
        let active = abs(moved.x) + abs(moved.y) > 0.5 || input.down || input.clicks > 0 || input.scroll != 0
        if active {
            if frame.pose == .nap && idle > 2 { meow() }
            idle = 0
        } else { idle += dt }

        // Shaking: five quick changes of direction within a second.
        if moved.x != 0 {
            let dir: CGFloat = moved.x > 0 ? 1 : -1
            if dir != turnDir {
                if abs(p.x - turnFrom) > 50 { turns.append(frame.time) }
                turnDir = dir; turnFrom = p.x - moved.x
            }
        }
        turns.removeAll { frame.time - $0 > 1 }
        if moves.dizzy, turns.count >= 5, dizzyClock < 0, !input.down { dizzyClock = 0; turns = [] }
        if dizzyClock >= 0 { dizzyClock += dt; if dizzyClock > Engine.dizzyLength { dizzyClock = -1; turns = [] } }

        // Pressing and dragging
        if input.clicks > 0 || (input.down && !wasDown) {
            pressAt = p; swatClock = 0
            if moves.swat { onCue(.pat); if Int.random(in: 0..<9) == 0 { meow() } }
        }
        wasDown = input.down
        if input.down { if moves.hang && !hanging && hypot(p.x - pressAt.x, p.y - pressAt.y) > 8 { hanging = true; dizzyClock = -1 } } else { hanging = false }
        swatClock += dt

        // Scrolling
        if moves.roll && input.scroll != 0 {
            rollLeft = 0.45
            spinSpeed = max(-22, min(22, spinSpeed + input.scroll * 0.35))
        }
        rollLeft -= dt
        spinSpeed *= CGFloat(exp(-dt * 3))
        frame.spin = rollLeft > 0 ? frame.spin + spinSpeed * k : 0

        // Movement
        let s = scale
        let before = pos
        if hanging {
            let grip = pt(p.x, p.y - CatArt.hangHeight * s)
            let ease = CGFloat(1 - exp(-dt * 38))
            pos = pt(pos.x + (grip.x - pos.x) * ease, pos.y + (grip.y - pos.y) * ease)
            // The body swings like a pendulum, dragged by sideways movement.
            swingSpeed += (-frame.swing * 90 - swingSpeed * 5) * k - moved.x * 0.05
            frame.swing = max(-1, min(1, frame.swing + swingSpeed * k))
            walking = false
        } else {
            frame.swing = 0; swingSpeed = 0
            if dizzyClock < 0 {
                if (p.x - pos.x) * facing < -12 * s { facing = -facing }
                var goal = pt(p.x - facing * 38 * s, p.y - 34 * s)
                goal.x = min(max(goal.x, bounds.minX + 24 * s), bounds.maxX - 24 * s)
                goal.y = min(max(goal.y, bounds.minY + 2), bounds.maxY - 20 * s)
                let d = hypot(goal.x - pos.x, goal.y - pos.y)
                if d > (walking ? 1.5 : 9) * s {
                    walking = true
                    let step = min(d, max(d * 8.5, 40 * s) * k)
                    pos = pt(pos.x + (goal.x - pos.x) / d * step, pos.y + (goal.y - pos.y) / d * step)
                } else { walking = false }
            } else { walking = false }
        }
        let v = pt((pos.x - before.x) / k, (pos.y - before.y) / k), speed = hypot(v.x, v.y) / s
        frame.stride += min(Double(speed) * dt / 46, dt * 3.6)
        let run = min(max((Double(speed) - 260) / 500, 0), 1)
        frame.speed += (run - frame.speed) * min(1, dt * 10)
        let slope = max(-0.4, min(0.4, v.y / (abs(v.x) + 260 * s) * 0.55))
        frame.lean += ((walking ? slope : 0) - frame.lean) * min(1, k * 12)

        // Choose the pose, most urgent first.
        let pose: Pose
        if hanging { pose = .hang }
        else if dizzyClock >= 0 { pose = .dizzy }
        else if rollLeft > 0 { pose = .roll }
        else if moves.swat && !walking && (swatClock < Engine.swatLength || input.down) { pose = .swat }
        else if walking { pose = .walk }
        else if moves.nap && idle > moves.napDelay { pose = .nap }
        else if moves.groom && idle > 4 && (idle - 4).truncatingRemainder(dividingBy: 8) < 2.6 { pose = .groom }
        else { pose = .sit }
        if pose != frame.pose { frame.pose = pose; frame.poseTime = 0 } else { frame.poseTime += dt }

        let u = swatClock / Engine.swatLength
        frame.swat = input.down ? CGFloat(min(1, u * 3)) : CGFloat(u < 0.3 ? u / 0.3 : max(0, 1 - (u - 0.3) / 0.7))
        let z = dizzyClock
        frame.fall = z < 0 ? 0 : CGFloat(smooth((z - 0.5) / 0.35) * (1 - smooth((z - Engine.dizzyLength + 0.35) / 0.35)))
        meowLeft = max(0, meowLeft - dt)
        frame.meow = CGFloat(sin(min(meowLeft, 0.55) / 0.55 * .pi))
        frame.facing = pose == .hang ? 1 : facing
        frame.target = pt((p.x - pos.x) / s * frame.facing, (p.y - pos.y) / s)
    }

    private func smooth(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t * t * (3 - 2 * t) }
}
