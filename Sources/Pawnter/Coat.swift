import Foundation

enum Pattern: String, Codable, CaseIterable, Identifiable {
    case solid, tabby, tuxedo, calico, points
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Coat: Hashable, Identifiable {
    var id: String
    var name: String
    var base: RGBA
    var light: RGBA      // muzzle, belly, socks
    var accent: RGBA     // stripes, patches, points
    var accent2: RGBA
    var eye: RGBA
    var pattern: Pattern

    var isDark: Bool { base.luminance < 0.25 }
    var ink: RGBA { isDark ? base.mixed(RGBA(0x08070C), 0.75) : base.mixed(RGBA(0x2A1A1F), 0.86) }
    /// Lines drawn on the face, which must stay readable on dark fur.
    var faceLine: RGBA { faceIsDark ? RGBA(0xC9C4D4) : ink }
    var faceIsDark: Bool { isDark || pattern == .points }

    static let all: [Coat] = [
        Coat(id: "marmalade", name: "Marmalade", base: RGBA(0xF2A154), light: RGBA(0xFFF0DC), accent: RGBA(0xD0702C), accent2: RGBA(0xD0702C), eye: RGBA(0x7FB65A), pattern: .tabby),
        Coat(id: "pebble", name: "Pebble", base: RGBA(0xA9ADB8), light: RGBA(0xF3F2F0), accent: RGBA(0x666B7A), accent2: RGBA(0x666B7A), eye: RGBA(0xF0BC4B), pattern: .tabby),
        Coat(id: "biscuit", name: "Biscuit", base: RGBA(0xFBF4E9), light: RGBA(0xFFFFFF), accent: RGBA(0xEC9447), accent2: RGBA(0x4A4048), eye: RGBA(0x6FB0C9), pattern: .calico),
        Coat(id: "domino", name: "Domino", base: RGBA(0x3A3743), light: RGBA(0xFBF8F4), accent: RGBA(0xFBF8F4), accent2: RGBA(0xFBF8F4), eye: RGBA(0x9CCB6A), pattern: .tuxedo),
        Coat(id: "latte", name: "Latte", base: RGBA(0xF3E3CC), light: RGBA(0xFBF3E6), accent: RGBA(0x6B4B3E), accent2: RGBA(0x6B4B3E), eye: RGBA(0x74C0EA), pattern: .points),
        Coat(id: "plum", name: "Plum", base: RGBA(0x4A4258), light: RGBA(0x6C6280), accent: RGBA(0x4A4258), accent2: RGBA(0x4A4258), eye: RGBA(0xF2A65E), pattern: .solid),
        Coat(id: "fog", name: "Fog", base: RGBA(0x8B9BB0), light: RGBA(0xB4C0D0), accent: RGBA(0x8B9BB0), accent2: RGBA(0x8B9BB0), eye: RGBA(0xB9D86C), pattern: .solid),
        Coat(id: "snowdrop", name: "Snowdrop", base: RGBA(0xFDFBF8), light: RGBA(0xFFFFFF), accent: RGBA(0xFDFBF8), accent2: RGBA(0xFDFBF8), eye: RGBA(0x68A9DE), pattern: .solid),
    ]

    static func custom(base: RGBA, eye: RGBA, pattern: Pattern) -> Coat {
        let dark = base.luminance < 0.25
        let white = RGBA(0xFFFFFF), black = RGBA(0x1D1418)
        let accent: RGBA = pattern == .tuxedo ? RGBA(0xFBF8F4) : (dark ? base.mixed(white, 0.28) : base.mixed(black, 0.42))
        return Coat(id: "custom", name: "Custom", base: base,
                    light: pattern == .tuxedo ? RGBA(0xFBF8F4) : base.mixed(white, dark ? 0.2 : 0.75),
                    accent: accent, accent2: pattern == .calico ? base.mixed(black, 0.75) : accent,
                    eye: eye, pattern: pattern)
    }
}
