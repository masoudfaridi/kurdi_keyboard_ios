import XCTest
import CoreGraphics

/// Port of PredictionTest.java: word prediction and swipe decoding with the real dictionaries.
/// The test target compiles Keyboard/Prediction directly, so the types are referenced as-is
/// (internal members such as `putDictionary` are visible).
final class PredictionTests: XCTestCase {

    private static var engine: PredictionEngine!
    private static var en: WordDictionary!
    private static var fa: WordDictionary!
    private static var ckb: WordDictionary!

    override class func setUp() {
        super.setUp()
        let bundle = Bundle(for: PredictionTests.self)
        do {
            en = try WordDictionary.load(lang: "en", bundle: bundle)
            fa = try WordDictionary.load(lang: "fa", bundle: bundle)
            ckb = try WordDictionary.load(lang: "ckb", bundle: bundle)
        } catch {
            fatalError("cannot load dictionaries from the test bundle: \(error)")
        }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("hist-" + UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        engine = PredictionEngine(historyDirectory: dir, bundle: nil)
        engine.putDictionary(en)
        engine.putDictionary(fa)
        engine.putDictionary(ckb)
    }

    private var engine: PredictionEngine { return PredictionTests.engine }

    func testEnglishCompletion() {
        var s = engine.suggest("en", prev: nil, typed: "hel", max: 3)
        XCTAssertTrue(s.contains("help") || s.contains("hello"), "\(s)")
        s = engine.suggest("en", prev: nil, typed: "Thx", max: 3)
        XCTAssertEqual("Thx", s.first) // unknown word is offered as typed
    }

    func testEnglishCorrection() {
        let s = engine.suggest("en", prev: nil, typed: "becuase", max: 3)
        XCTAssertTrue(s.contains("because"), "\(s)")
    }

    func testPersianCompletion() {
        var s = engine.suggest("fa", prev: nil, typed: "\u{633}\u{644}\u{627}", max: 3)          // سلا
        XCTAssertTrue(s.contains("\u{633}\u{644}\u{627}\u{645}"), "\(s)")                       // سلام
        // Arabic yeh/kaf typed by some keyboards still match
        s = engine.suggest("fa", prev: nil, typed: "\u{643}\u{62A}\u{627}", max: 3)             // كتا
        XCTAssertTrue(s.contains("\u{6A9}\u{62A}\u{627}\u{628}"), "\(s)")                       // کتاب
    }

    func testKurdishCompletionWithOldStyleHeh() {
        // the 2017 keyboard types ه for ە: "کە" must still find Kurdish words
        var s = engine.suggest("ckb", prev: nil, typed: "\u{6A9}\u{648}\u{631}\u{62F}\u{633}\u{62A}", max: 3) // کوردست
        XCTAssertTrue(s.contains("\u{6A9}\u{648}\u{631}\u{62F}\u{633}\u{62A}\u{627}\u{646}"), "\(s)")        // کوردستان
        s = engine.suggest("ckb", prev: nil, typed: "\u{628}\u{647}", max: 3)                                  // به
        XCTAssertTrue(s.contains("\u{628}\u{6D5}"), "\(s)")                                                    // بە
    }

    func testLanguageDetection() {
        XCTAssertEqual("ckb", PredictionEngine.languageFor("fa", word: "\u{695}\u{6C6}\u{698}"))     // ڕۆژ
        XCTAssertEqual("en", PredictionEngine.languageFor("fa", word: "hi"))
        XCTAssertEqual("fa", PredictionEngine.languageFor("fa", word: "\u{633}\u{644}\u{627}\u{645}")) // سلام
    }

    func testLearningAndNextWord() {
        for _ in 0..<3 { engine.learn("en", prev: "good", word: "morning") }
        let next = engine.suggest("en", prev: "good", typed: "", max: 3)
        XCTAssertEqual("morning", next.first)
        engine.learn("en", prev: nil, word: "kurdikeyboard")
        engine.learn("en", prev: nil, word: "kurdikeyboard")
        XCTAssertTrue(engine.suggest("en", prev: nil, typed: "kurdik", max: 3).contains("kurdikeyboard"))
    }

    // ---------------------------------------------------------------- swipe

    private static let QWERTY = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    private static let KW = 100, KH = 150

    private static func qwertyDecoder() -> SwipeDecoder {
        var codes: [[Int]] = [], rects: [CGRect] = []
        for (row, letters) in QWERTY.enumerated() {
            let offset = row * KW / 2
            for (i, u) in letters.utf16.enumerated() {
                codes.append([Int(u)])
                rects.append(CGRect(x: offset + i * KW, y: row * KH, width: KW, height: KH))
            }
        }
        return SwipeDecoder(codes: codes, rects: rects)
    }

    private static func center(_ c: UInt16) -> (x: Float, y: Float) {
        for (row, letters) in QWERTY.enumerated() {
            if let i = Array(letters.utf16).firstIndex(of: c) {
                return (Float(row * KW / 2 + i * KW) + Float(KW) / 2, Float(row * KH) + Float(KH) / 2)
            }
        }
        fatalError("no key for \(c)")
    }

    /// a sloppy finger path: key centres + noise, with intermediate points
    private static func gesture(_ word: String, _ rnd: inout JavaRandom) -> (xs: [Float], ys: [Float]) {
        var xs: [Float] = [], ys: [Float] = []
        var prev: (x: Float, y: Float)? = nil
        for c in word.utf16 {
            let p = center(c)
            let gx = Float(rnd.nextGaussian())
            let qx = p.x + gx * Float(KW) * 0.22
            let gy = Float(rnd.nextGaussian())
            let qy = p.y + gy * Float(KH) * 0.22
            if let pr = prev {
                for s in 1...6 {
                    let t = Float(s) / 7
                    xs.append(pr.x + t * (qx - pr.x))
                    ys.append(pr.y + t * (qy - pr.y))
                }
            }
            xs.append(qx); ys.append(qy)
            prev = (qx, qy)
        }
        return (xs, ys)
    }

    func testSwipeEnglishWords() {
        let d = PredictionTests.qwertyDecoder()
        XCTAssertTrue(d.isUsable())
        let words = ["hello", "keyboard", "the", "world", "because", "people", "thanks",
                     "good", "morning", "language", "write", "phone", "about", "really", "think"]
        var rnd = JavaRandom(7)
        var top1 = 0, top3 = 0
        var misses = ""
        for w in words {
            let g = PredictionTests.gesture(w, &rnd)
            let r = d.decode(xs: g.xs, ys: g.ys, count: g.xs.count, dict: PredictionTests.en,
                             engine: engine, lang: "en", prevWord: nil, max: 3)
            if r.first == w { top1 += 1 }
            if r.contains(w) { top3 += 1 } else { misses += "\(w)->\(r) " }
        }
        print("swipe top1=\(top1) top3=\(top3)/\(words.count) \(misses)")
        XCTAssertTrue(top3 >= words.count - 2, "top3 \(top3) misses: \(misses)")
        XCTAssertTrue(top1 >= words.count * 2 / 3, "top1 \(top1)")
    }

    func testDistance() {
        XCTAssertEqual(1, PredictionEngine.distance("teh", "the", 2))
        XCTAssertEqual(1, PredictionEngine.distance("helo", "hello", 2))
        XCTAssertEqual(3, PredictionEngine.distance("abc", "xyz", 2))
    }

    // extra checks for the Swift port

    func testKeyNormalization() {
        XCTAssertEqual(TextNormalizer.key("Hello"), "hello")
        XCTAssertEqual(TextNormalizer.key("\u{643}\u{62A}\u{627}\u{628}"), "\u{6A9}\u{62A}\u{627}\u{628}") // كتاب -> کتاب
        XCTAssertEqual(TextNormalizer.key("\u{646}\u{200C}\u{645}"), "\u{646}\u{645}")                     // ZWNJ dropped
        XCTAssertEqual(TextNormalizer.key("\u{644}\u{658}"), "\u{6B5}")                                    // ل + ٘ -> ڵ
    }

    func testWordHelpers() {
        let before = "good morn"
        let curLen = PredictionEngine.trailingWordLength(before)
        XCTAssertEqual(curLen, 4)
        XCTAssertEqual(PredictionEngine.suffix(before, utf16Length: curLen), "morn")
        XCTAssertEqual(PredictionEngine.previousWord(before, currentLength: curLen), "good")
        XCTAssertNil(PredictionEngine.previousWord("good", currentLength: 4))
        // ZWNJ is part of a word
        XCTAssertEqual(PredictionEngine.trailingWordLength("\u{645}\u{6CC}\u{200C}\u{631}"), 4)
    }
}

/// java.util.Random (48-bit LCG + polar Gaussian), so the swipe test sees the same noise as on Android.
struct JavaRandom {
    private static let multiplier: UInt64 = 0x5DEECE66D
    private static let mask: UInt64 = (1 << 48) - 1
    private var seed: UInt64
    private var nextNextGaussian = 0.0
    private var haveNextNextGaussian = false

    init(_ seed: Int64) {
        self.seed = (UInt64(bitPattern: seed) ^ JavaRandom.multiplier) & JavaRandom.mask
    }

    private mutating func next(_ bits: Int) -> Int32 {
        seed = (seed &* JavaRandom.multiplier &+ 0xB) & JavaRandom.mask
        return Int32(truncatingIfNeeded: seed >> UInt64(48 - bits))
    }

    mutating func nextDouble() -> Double {
        let hi = Int64(next(26))
        let lo = Int64(next(27))
        return Double((hi << 27) + lo) * 0x1.0p-53
    }

    mutating func nextGaussian() -> Double {
        if haveNextNextGaussian {
            haveNextNextGaussian = false
            return nextNextGaussian
        }
        var v1 = 0.0, v2 = 0.0, s = 0.0
        repeat {
            v1 = 2 * nextDouble() - 1
            v2 = 2 * nextDouble() - 1
            s = v1 * v1 + v2 * v2
        } while s >= 1 || s == 0
        let mul = (-2 * log(s) / s).squareRoot()
        nextNextGaussian = v2 * mul
        haveNextNextGaussian = true
        return v1 * mul
    }
}
