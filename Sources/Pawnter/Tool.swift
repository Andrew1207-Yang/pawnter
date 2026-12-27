import AppKit

/// Command-line helpers used by build.sh: export the artwork, and test the behaviour engine.
enum Tool {
    static func run(_ args: [String]) -> Int32? {
        guard args.count >= 2 else { return nil }
        switch args[1] {
        case "--export-art" where args.count == 3: exportArt(args[2]); return 0
        case "--sheet" where args.count == 3: sheet(args[2]); return 0
        case "--icon" where args.count == 3: icon(args[2]); return 0
        case "--self-test": return selfTest()
        case "--live-check" where args.count == 3: return liveCheck(args[2])
        default: return nil
        }
    }

    static func sample(_ p: Pose) -> Frame {
        var f = Frame(pose: p, time: 1.3, poseTime: 5)
        switch p {
        case .walk: f.stride = 0.12
        case .swat: f.swat = 1
        case .roll: f.spin = -0.35
        case .hang: f.swing = 0.22; f.target = pt(0, 100)
        default: break
        }
        return f
    }

    static func bitmap(_ w: Int, _ h: Int, _ body: (CGContext) -> Void) -> Data {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(ctx)
        return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    }

    static func exportArt(_ dir: String) {
        let fm = FileManager.default
        for coat in Coat.all {
            let sub = "\(dir)/\(coat.id)"
            try? fm.createDirectory(atPath: sub, withIntermediateDirectories: true)
            for p in Pose.allCases {
                try? svg(CatArt.draw(sample(p), Look(coat: coat)), box: CGRect(x: -75, y: -10, width: 150, height: 120))
                    .write(toFile: "\(sub)/\(p.rawValue).svg", atomically: true, encoding: .utf8)
            }
        }
        try? fm.createDirectory(atPath: "\(dir)/pointers", withIntermediateDirectories: true)
        for m in Marker.allCases where m != .none {
            try? svg(m.draw(color: RGBA(0xF2A154), pressed: false), box: Marker.bounds)
                .write(toFile: "\(dir)/pointers/\(m.rawValue).svg", atomically: true, encoding: .utf8)
        }
    }

    /// Contact sheet of every coat and pose, for checking the drawing by eye.
    static func sheet(_ out: String) {
        let cw = 300, ch = 250, cols = Pose.allCases.count, rows = Coat.all.count + 1
        let data = bitmap(cw * cols, ch * rows) { ctx in
            for r in 0..<rows {
                let dark = r % 2 == 1
                ctx.setFillColor((dark ? RGBA(0x24262E) : RGBA(0xE9EDF0)).cg)
                ctx.fill(CGRect(x: 0, y: (rows - 1 - r) * ch, width: cw * cols, height: ch))
                for (i, p) in Pose.allCases.enumerated() {
                    ctx.saveGState()
                    ctx.translateBy(x: CGFloat(i * cw + cw / 2), y: CGFloat((rows - 1 - r) * ch + 22)); ctx.scaleBy(x: 2, y: 2)
                    if r < Coat.all.count {
                        ctx.draw(CatArt.draw(sample(p), Look(coat: Coat.all[r], accessory: r % 3 == 1 ? .bell : .bandana)))
                    } else if i < 3 {
                        ctx.translateBy(x: 0, y: 50); ctx.scaleBy(x: 1.6, y: 1.6); ctx.draw(Marker.allCases[i].draw(color: RGBA(0xF2A154), pressed: false))
                    } else {
                        ctx.draw(CatArt.draw(sample(p), Look(outline: .glow)))
                    }
                    ctx.restoreGState()
                }
            }
        }
        try? data.write(to: URL(fileURLWithPath: out))
    }

    static func icon(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                           ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
            let data = bitmap(px, px) { ctx in
                let k = CGFloat(px) / 1024
                ctx.scaleBy(x: k, y: k)
                ctx.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil))
                ctx.clip()
                ctx.setFillColor(RGBA(0x2E9C92).cg); ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
                ctx.setFillColor(RGBA(0x57B9AE).cg); ctx.addPath(oval(512, 180, 520, 330)); ctx.fillPath()
                ctx.translateBy(x: 512, y: 470); ctx.scaleBy(x: 13.5, y: 13.5)
                ctx.draw(CatArt.head(Look()))
            }
            try? data.write(to: URL(fileURLWithPath: "\(dir)/icon_\(name).png"))
        }
    }
}
