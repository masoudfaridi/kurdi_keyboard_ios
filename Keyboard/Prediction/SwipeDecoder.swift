import Foundation
import CoreGraphics

/// Turns a swipe (glide) gesture over the letter keys into words.
///
/// Shape matching in the spirit of SHARK2: for every dictionary word that starts near the
/// first touch point and ends near the last one, the "ideal" path through its key centres
/// is compared with the finger's path (both resampled to the same number of points).
/// Words whose letters the finger never came near are rejected early. The final score
/// mixes the shape distance with word frequency and what the user typed before.
///
/// Coordinates are measured in key units (x / key width, y / key height) so the same
/// thresholds work on every screen size.
///
/// Port of `com.kurdikeyboard.predict.SwipeDecoder` (same constants, Float math like Java).
/// Letters are UTF-16 code units of the normalized key (Java `char`).
public final class SwipeDecoder {

    private static let N = 48                    // resampling points
    private static let END_RADIUS: Float = 1.25
    private static let PASS_RADIUS: Float = 1.1

    private struct P { let x: Float; let y: Float }

    private let centers: [UInt16: P]
    private let keyW: Float, keyH: Float

    /// - Parameters:
    ///   - codes: primary + alternative character codes of each key (Android `Key.codes`)
    ///   - rects: frame of each key (same order as `codes`), in the coordinate space of the touch points
    public init(codes: [[Int]], rects: [CGRect]) {
        var widths: [Float] = [], heights: [Float] = []
        var raw: [UInt16: P] = [:]
        let count = Swift.min(codes.count, rects.count)
        // primary codes first, so the key that shows a letter wins over a long-press alternative
        for pass in 0..<2 {
            for k in 0..<count {
                let c = codes[k]
                let r = rects[k]
                if c.isEmpty || c[0] <= 0 || !SwipeDecoder.isLetter(c[0]) { continue }
                let x = Float(r.origin.x), y = Float(r.origin.y)
                let w = Float(r.size.width), h = Float(r.size.height)
                if pass == 0 { widths.append(w); heights.append(h) }
                let from = pass == 0 ? 0 : 1
                let to = pass == 0 ? 1 : c.count
                if from >= to { continue }
                for j in from..<to {
                    if c[j] <= 0 || !SwipeDecoder.isLetter(c[j]) { continue }
                    let nk = TextNormalizer.keyUnits([UInt16(truncatingIfNeeded: c[j])])  // Java (char) cast
                    if nk.count != 1 { continue }
                    let ch = nk[0]
                    if raw[ch] == nil { raw[ch] = P(x: x + w / 2, y: y + h / 2) }
                }
            }
        }
        let kw = SwipeDecoder.median(widths, 1)
        let kh = SwipeDecoder.median(heights, 1)
        keyW = kw
        keyH = kh
        centers = raw.mapValues { P(x: $0.x / kw, y: $0.y / kh) }
    }

    /// Same as Java: `rects` as `[x, y, width, height]` integer arrays.
    public convenience init(codes: [[Int]], rects: [[Int]]) {
        self.init(codes: codes, rects: rects.map { r in
            r.count >= 4 ? CGRect(x: r[0], y: r[1], width: r[2], height: r[3]) : .zero
        })
    }

    public func isUsable() -> Bool { return centers.count >= 10 }

    public func keyWidth() -> Float { return keyW }

    private static func median(_ l: [Float], _ def: Float) -> Float {
        if l.isEmpty { return def }
        let s = l.sorted()
        return Swift.max(1, s[s.count / 2])
    }

    /// Java `Character.isLetter(int codePoint)`
    private static func isLetter(_ code: Int) -> Bool {
        guard code >= 0, code <= 0x10FFFF, let sc = Unicode.Scalar(UInt32(code)) else { return false }
        switch sc.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return true
        default:
            return false
        }
    }

    private struct Scored { let word: String; let score: Double }

    /// Best words for the gesture, best first (empty if nothing fits).
    /// `xs`/`ys`: the touch points (same coordinate space as the key rects), `count` of them used.
    public func decode(xs: [Float], ys: [Float], count: Int, dict: WordDictionary?, engine: PredictionEngine,
                       lang: String, prevWord: String?, max limit: Int) -> [String] {
        var out: [String] = []
        let n = Swift.min(count, xs.count, ys.count)
        guard let dict = dict, n >= 2 else { return out }

        // finger path in key units, without duplicate points
        var px = [Float](repeating: 0, count: n), py = [Float](repeating: 0, count: n)
        var m = 0
        for i in 0..<n {
            let x = xs[i] / keyW, y = ys[i] / keyH
            if m > 0 && abs(x - px[m - 1]) < 0.02 && abs(y - py[m - 1]) < 0.02 { continue }
            px[m] = x; py[m] = y; m += 1
        }
        if m < 2 { return out }
        let pathLen = SwipeDecoder.length(px, py, m)
        if pathLen < 0.8 { return out }
        let user = SwipeDecoder.resample(px, py, m, SwipeDecoder.N)

        let startSet = near(px[0], py[0])
        let endSet = near(px[m - 1], py[m - 1])
        if startSet.isEmpty || endSet.isEmpty { return out }

        let hist = engine.history(lang)
        var nextCounts: [String: Int] = [:]
        if let p = prevWord, !p.isEmpty { nextCounts = hist.following(p) }

        var best: [[UInt16]: Scored] = [:]
        var ix = [Float](repeating: 0, count: 64), iy = [Float](repeating: 0, count: 64)
        dict.keyStorage.withUnsafeBufferPointer { kb in
            for (stCh, stDist) in startSet {
                for pos in dict.prefixRange(units: [stCh]) {
                    let wi = dict.wordAtSorted(pos)
                    let key = UnsafeBufferPointer(rebasing: kb[dict.keyRange(wi)])
                    guard var s = scoreWord(key, px, py, m, pathLen, user, endSet, &ix, &iy) else { continue }
                    let w = dict.word(wi)
                    s += 1.6 * Double(255 - dict.freq(wi)) / 255.0
                    s -= SwipeDecoder.bonus(hist.count(w), nextCounts[w])
                    s += 0.5 * Double(stDist + (endSet[key[key.count - 1]] ?? 0))
                    let k = Array(key)
                    if let old = best[k], !(s < old.score) { continue }
                    best[k] = Scored(word: w, score: s)
                }
            }
        }
        // words only the user knows (typed at least twice)
        for e in hist.allWords() {
            if e.count < 2 { continue }
            let key = e.key
            if key.count < 2 { continue }
            guard let startDist = startSet[key[0]] else { continue }
            let scored = key.withUnsafeBufferPointer { kbuf in
                scoreWord(kbuf, px, py, m, pathLen, user, endSet, &ix, &iy)
            }
            guard var s = scored else { continue }
            s += 0.8 - SwipeDecoder.bonus(e.count, nextCounts[e.word])
            s += 0.5 * Double(startDist + (endSet[key[key.count - 1]] ?? 0))
            if let old = best[key], !(s < old.score) { continue }
            best[key] = Scored(word: e.word, score: s)
        }

        // best (lowest) first; ties alphabetical (Java's came from HashMap iteration order)
        let list = best.values.sorted { a, b in a.score != b.score ? a.score < b.score : a.word < b.word }
        for sc in list {
            if out.count >= limit { break }
            out.append(sc.word)
        }
        return out
    }

    /// Convenience: the touch path as points.
    public func decode(points: [CGPoint], dict: WordDictionary?, engine: PredictionEngine,
                       lang: String, prevWord: String?, max limit: Int) -> [String] {
        return decode(xs: points.map { Float($0.x) }, ys: points.map { Float($0.y) }, count: points.count,
                      dict: dict, engine: engine, lang: lang, prevWord: prevWord, max: limit)
    }

    private static func bonus(_ count: Int, _ bigram: Int?) -> Double {
        var b = 0.0
        if count > 0 { b += Swift.min(0.8, 0.3 * log(1 + Double(count))) }
        if let g = bigram, g > 0 { b += Swift.min(1.0, 0.45 * log(1 + Double(g))) }
        return b
    }

    /// shape distance (lower is better) or nil if the word cannot match (Java: MAX_VALUE)
    private func scoreWord(_ key: UnsafeBufferPointer<UInt16>, _ px: [Float], _ py: [Float], _ m: Int,
                           _ pathLen: Float, _ user: (x: [Float], y: [Float]), _ endSet: [UInt16: Float],
                           _ ix: inout [Float], _ iy: inout [Float]) -> Double? {
        let len = key.count
        if len < 2 || len > 60 { return nil }
        if endSet[key[len - 1]] == nil { return nil }
        // ideal path through the key centres, repeated letters collapsed
        var k = 0
        var last: UInt16 = 0
        for i in 0..<len {
            let c = key[i]
            if c == last { continue }
            guard let p = centers[c] else { return nil }
            ix[k] = p.x; iy[k] = p.y; k += 1
            last = c
        }
        let idealLen = SwipeDecoder.length(ix, iy, k)
        if idealLen > pathLen * 1.7 + 1.2 || idealLen < pathLen * 0.45 - 1.2 { return nil }
        // the finger must pass near every letter, in order
        let pass2 = SwipeDecoder.PASS_RADIUS * SwipeDecoder.PASS_RADIUS
        var j = 0
        for i in 0..<k {
            while j < m && SwipeDecoder.dist2(px[j], py[j], ix[i], iy[i]) > pass2 { j += 1 }
            if j >= m { return nil }
        }
        let ideal = SwipeDecoder.resample(ix, iy, k, SwipeDecoder.N)
        var d = 0.0
        for i in 0..<SwipeDecoder.N {
            d += Double(SwipeDecoder.dist2(ideal.x[i], ideal.y[i], user.x[i], user.y[i])).squareRoot()
        }
        return 3.0 * d / Double(SwipeDecoder.N)
    }

    private func near(_ x: Float, _ y: Float) -> [UInt16: Float] {
        var out: [UInt16: Float] = [:]
        for (ch, p) in centers {
            let d = SwipeDecoder.dist2(x, y, p.x, p.y).squareRoot()
            if d <= SwipeDecoder.END_RADIUS { out[ch] = d }
        }
        return out
    }

    @inline(__always)
    private static func dist2(_ ax: Float, _ ay: Float, _ bx: Float, _ by: Float) -> Float {
        let dx = ax - bx, dy = ay - by
        return dx * dx + dy * dy
    }

    private static func length(_ x: [Float], _ y: [Float], _ n: Int) -> Float {
        var l: Float = 0
        if n < 2 { return l }
        for i in 1..<n { l += dist2(x[i - 1], y[i - 1], x[i], y[i]).squareRoot() }
        return l
    }

    /// n points spread evenly along the polyline of the first m points
    static func resample(_ x: [Float], _ y: [Float], _ m: Int, _ n: Int) -> (x: [Float], y: [Float]) {
        var ox = [Float](repeating: 0, count: n), oy = [Float](repeating: 0, count: n)
        let total = length(x, y, m)
        if m == 1 || total == 0 {
            for i in 0..<n { ox[i] = x[0]; oy[i] = y[0] }
            return (ox, oy)
        }
        let step = total / Float(n - 1)
        var seg = 1
        var segStart: Float = 0 // distance at point seg-1
        var segLen = dist2(x[0], y[0], x[1], y[1]).squareRoot()
        for i in 0..<n {
            let target = Float(i) * step
            while seg < m - 1 && segStart + segLen < target {
                segStart += segLen
                seg += 1
                segLen = dist2(x[seg - 1], y[seg - 1], x[seg], y[seg]).squareRoot()
            }
            let t: Float = segLen == 0 ? 0 : Swift.min(1, Swift.max(0, (target - segStart) / segLen))
            ox[i] = x[seg - 1] + t * (x[seg] - x[seg - 1])
            oy[i] = y[seg - 1] + t * (y[seg] - y[seg - 1])
        }
        return (ox, oy)
    }
}
