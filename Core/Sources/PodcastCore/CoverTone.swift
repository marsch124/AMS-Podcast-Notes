import Foundation

/// The colour the player takes from a show's cover: its strongest colour, never so light that white words on it
/// become hard to read, and never teal (it moves to blue). A cover without colour gives a calm grey-blue.
public enum CoverTone {
    public struct RGB: Equatable, Sendable {
        public var r, g, b: Double
        public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    }
    public static let plain = RGB(0.27, 0.32, 0.42)
    /// White words on it stay readable; the page darkens it further downwards.
    static let lightest = 0.24, darkest = 0.05

    /// `pixels`: red, green, blue, and one byte that is not used, four bytes each.
    public static func pick(_ pixels: [UInt8]) -> RGB {
        var sums = [(w: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
        var i = 0
        while i + 3 < pixels.count {
            let c = RGB(Double(pixels[i]) / 255, Double(pixels[i + 1]) / 255, Double(pixels[i + 2]) / 255)
            i += 4
            let (h, s, v) = hsv(c)
            let w = s * s * v
            guard s > 0.2, v > 0.15 else { continue }
            let n = min(11, Int(h * 12))
            sums[n].w += w; sums[n].r += c.r * w; sums[n].g += c.g * w; sums[n].b += c.b * w
        }
        let all = Double(max(1, pixels.count / 4))
        guard let best = sums.max(by: { $0.w < $1.w }), best.w / all > 0.02 else { return plain }
        return readable(RGB(best.r / best.w, best.g / best.w, best.b / best.w))
    }

    static func readable(_ c: RGB) -> RGB {
        var (h, s, v) = hsv(c)
        if h > 0.43, h < 0.55 { h = 0.6 }
        var out = rgb(h, s, v)
        while light(out) > lightest, v > 0.05 { v -= 0.02; out = rgb(h, s, v) }
        while light(out) < darkest, v < 0.98 || s > 0.3 {
            if v < 0.98 { v += 0.02 } else { s -= 0.02 }
            out = rgb(h, s, v)
        }
        return out
    }
    static func light(_ c: RGB) -> Double {
        func l(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(c.r) + 0.7152 * l(c.g) + 0.0722 * l(c.b)
    }
    static func hsv(_ c: RGB) -> (h: Double, s: Double, v: Double) {
        let top = max(c.r, c.g, c.b), low = min(c.r, c.g, c.b), d = top - low
        guard d > 0, top > 0 else { return (0, 0, top) }
        var h = top == c.r ? (c.g - c.b) / d : top == c.g ? 2 + (c.b - c.r) / d : 4 + (c.r - c.g) / d
        if h < 0 { h += 6 }
        return (h / 6, d / top, top)
    }
    static func rgb(_ h: Double, _ s: Double, _ v: Double) -> RGB {
        let x = h * 6, n = Int(x) % 6, f = x - x.rounded(.down)
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        switch n {
        case 0: return RGB(v, t, p)
        case 1: return RGB(q, v, p)
        case 2: return RGB(p, v, t)
        case 3: return RGB(p, q, v)
        case 4: return RGB(t, p, v)
        default: return RGB(v, p, q)
        }
    }
}

/// Search over the shows: every word typed is in the name or the author.
public enum ShowSearch {
    public static func filter(_ shows: [Show], _ query: String) -> [Show] {
        let wanted = NoteSearch.plain(query).split(whereSeparator: \.isWhitespace)
        guard !wanted.isEmpty else { return [] }
        return shows.filter { s in
            let hay = NoteSearch.plain(s.title + "\n" + s.author)
            return wanted.allSatisfy { hay.contains($0) }
        }
    }
}
