import CoreGraphics
import Foundation

/// A tiny vector display list. Everything the app draws is built from these
/// shapes, so the same artwork can go to the screen or out to an SVG file.

struct RGBA: Codable, Hashable {
    var r: Double, g: Double, b: Double, a: Double = 1

    init(_ hex: UInt32, _ alpha: Double = 1) {
        r = Double((hex >> 16) & 255) / 255
        g = Double((hex >> 8) & 255) / 255
        b = Double(hex & 255) / 255
        a = alpha
    }
    init(r: Double, g: Double, b: Double, a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }

    var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    var hex: String {
        String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
    func mixed(_ o: RGBA, _ t: Double) -> RGBA {
        RGBA(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t, a: a + (o.a - a) * t)
    }
    func alpha(_ v: Double) -> RGBA { RGBA(r: r, g: g, b: b, a: v) }
}

struct Shape {
    var path: CGPath
    var fill: RGBA? = nil
    var stroke: RGBA? = nil
    var width: CGFloat = 0
    var butt = false
    var clip: CGPath? = nil

    func applying(_ t: CGAffineTransform) -> Shape {
        var t = t
        var s = self
        s.path = path.copy(using: &t) ?? path
        s.clip = clip.flatMap { $0.copy(using: &t) }
        s.width = width * sqrt(abs(t.a * t.d - t.b * t.c))
        return s
    }
}

/// One coloured piece of the cat: a filled outline, or a thick rounded line (limbs, tail).
struct Part {
    var path: CGPath
    var line: CGFloat? = nil
    var color: RGBA
    var deco: [Shape] = []
}

final class Canvas {
    private(set) var shapes: [Shape] = []
    private var halo: [Shape] = []
    private var stack: [CGAffineTransform] = [.identity]
    var ink: RGBA
    var inkWidth: CGFloat
    var haloColor: RGBA?
    var haloWidth: CGFloat = 2.2

    init(ink: RGBA, inkWidth: CGFloat, halo: RGBA? = nil) {
        self.ink = ink; self.inkWidth = inkWidth; self.haloColor = halo
    }

    var drawing: [Shape] { halo + shapes }

    func with(_ t: CGAffineTransform, _ body: () -> Void) {
        stack.append(t.concatenating(stack.last!))
        body()
        stack.removeLast()
    }

    func add(_ s: Shape) { shapes.append(s.applying(stack.last!)) }
    func fill(_ p: CGPath, _ c: RGBA) { add(Shape(path: p, fill: c)) }
    func line(_ p: CGPath, _ c: RGBA, _ w: CGFloat) { add(Shape(path: p, stroke: c, width: w)) }

    /// Parts in one group share a single outline, so joints between them have no seam.
    func group(_ parts: [Part]) {
        let t = stack.last!
        if let haloColor {
            let grow = 2 * (inkWidth + haloWidth)
            for p in parts {
                halo.append(Shape(path: p.path, fill: p.line == nil ? haloColor : nil, stroke: haloColor,
                                  width: (p.line ?? 0) + grow).applying(t))
            }
        }
        if inkWidth > 0 {
            for p in parts {
                add(Shape(path: p.path, fill: p.line == nil ? ink : nil, stroke: ink, width: (p.line ?? 0) + 2 * inkWidth))
            }
        }
        for p in parts {
            if let w = p.line { line(p.path, p.color, w) } else { fill(p.path, p.color) }
            p.deco.forEach(add)
        }
    }
}

extension CGContext {
    func draw(_ shapes: [Shape]) {
        setLineJoin(.round)
        for s in shapes {
            if let clip = s.clip { saveGState(); addPath(clip); self.clip() }
            if let f = s.fill { addPath(s.path); setFillColor(f.cg); fillPath() }
            if let k = s.stroke, s.width > 0 {
                addPath(s.path)
                setStrokeColor(k.cg); setLineWidth(s.width); setLineCap(s.butt ? .butt : .round)
                strokePath()
            }
            if s.clip != nil { restoreGState() }
        }
    }
}

// MARK: - Path helpers

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2), transform: nil)
}
func segment(_ pts: [CGPoint], closed: Bool = false) -> CGPath {
    let p = CGMutablePath(); p.addLines(between: pts); if closed { p.closeSubpath() }; return p
}
func bend(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint) -> CGPath {
    let p = CGMutablePath(); p.move(to: a); p.addQuadCurve(to: b, control: c); return p
}
func roundedTriangle(_ a: CGPoint, _ tip: CGPoint, _ b: CGPoint, _ r: CGFloat) -> CGPath {
    let p = CGMutablePath(); p.move(to: a)
    p.addArc(tangent1End: tip, tangent2End: b, radius: r); p.addLine(to: b); p.closeSubpath(); return p
}
extension CGAffineTransform {
    static func rotation(_ angle: CGFloat, around c: CGPoint) -> CGAffineTransform {
        CGAffineTransform(translationX: -c.x, y: -c.y)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: c.x, y: c.y))
    }
    static func at(_ x: CGFloat, _ y: CGFloat, scale: CGFloat = 1, angle: CGFloat = 0) -> CGAffineTransform {
        CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: x, y: y))
    }
}

// MARK: - SVG

func svg(_ shapes: [Shape], box: CGRect) -> String {
    func n(_ v: CGFloat) -> String { String(format: "%.2f", v) }
    func d(_ path: CGPath) -> String {
        var out = ""
        path.applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: out += "M\(n(p[0].x)) \(n(p[0].y))"
            case .addLineToPoint: out += "L\(n(p[0].x)) \(n(p[0].y))"
            case .addQuadCurveToPoint: out += "Q\(n(p[0].x)) \(n(p[0].y)) \(n(p[1].x)) \(n(p[1].y))"
            case .addCurveToPoint: out += "C\(n(p[0].x)) \(n(p[0].y)) \(n(p[1].x)) \(n(p[1].y)) \(n(p[2].x)) \(n(p[2].y))"
            case .closeSubpath: out += "Z"
            @unknown default: break
            }
        }
        return out
    }
    var defs = "", body = ""
    for (i, s) in shapes.enumerated() {
        var a = "d=\"\(d(s.path))\""
        a += s.fill.map { " fill=\"\($0.hex)\"" + ($0.a < 1 ? " fill-opacity=\"\($0.a)\"" : "") } ?? " fill=\"none\""
        if let k = s.stroke, s.width > 0 {
            a += " stroke=\"\(k.hex)\" stroke-width=\"\(n(s.width))\" stroke-linejoin=\"round\" stroke-linecap=\"\(s.butt ? "butt" : "round")\""
            if k.a < 1 { a += " stroke-opacity=\"\(k.a)\"" }
        }
        if let c = s.clip {
            defs += "<clipPath id=\"c\(i)\"><path d=\"\(d(c))\"/></clipPath>\n"
            a += " clip-path=\"url(#c\(i))\""
        }
        body += "<path \(a)/>\n"
    }
    return """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="\(n(box.minX)) \(n(-box.maxY)) \(n(box.width)) \(n(box.height))">
    <defs>
    \(defs)</defs>
    <g transform="scale(1 -1)">
    \(body)</g>
    </svg>
    """
}
