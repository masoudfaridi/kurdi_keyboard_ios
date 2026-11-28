import XCTest
import UIKit

/// Renders the real KeyboardView with every theme (and every popup style) into contact sheets,
/// so the drawing can be checked by eye without a device. CI uploads /tmp/kk-renders as an artifact.
final class ThemeRenderTests: XCTestCase {

    private let outDir = URL(fileURLWithPath: "/tmp/kk-renders", isDirectory: true)

    override func setUp() {
        super.setUp()
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        LayoutStore.use(bundle: Bundle(for: ThemeRenderTests.self))
    }

    private final class State: KeyboardViewDelegate {
        var isShifted = false
        var isCapsLock = false
        var language = "kr"
        var multiChangeCode = 46
        var enterSymbol = "return"
        var doubleTapEnabled = true
        func keyDown(_ key: KeyDef) {}
        func keyTapped(_ key: KeyDef) {}
        func keyLongPressed(_ key: KeyDef) -> Bool { false }
        func popupChosen(code: Int, label: String?) {}
        func spaceCursor(forward: Bool) {}
        func languageChosen(code: Int) {}
        func swipeAllowed() -> Bool { false }
        func swipeFinished(points: [CGPoint]) {}
    }

    private func keyboardImage(theme: KeyboardTheme, layout: String, language: String, size: CGSize) -> UIImage {
        let state = State()
        state.language = language
        let v = KeyboardView(frame: CGRect(origin: .zero, size: size))
        v.delegate = state
        if let l = LayoutStore.layout(layout) { v.setLayout(l) }
        v.theme = theme
        v.layoutIfNeeded()
        let r = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 2; return f }())
        return r.image { ctx in
            UIColor(argb: theme.bg).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            v.draw(CGRect(origin: .zero, size: size))
        }
    }

    private func sheet(_ cells: [(String, UIImage)], cellSize: CGSize, columns: Int, name: String) {
        let labelH: CGFloat = 22
        let rows = (cells.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * cellSize.width, height: CGFloat(rows) * (cellSize.height + labelH))
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let img = UIGraphicsImageRenderer(size: size, format: f).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            for (i, c) in cells.enumerated() {
                let x = CGFloat(i % columns) * cellSize.width
                let y = CGFloat(i / columns) * (cellSize.height + labelH)
                (c.0 as NSString).draw(at: CGPoint(x: x + 6, y: y + 3),
                                       withAttributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.black])
                c.1.draw(in: CGRect(x: x, y: y + labelH, width: cellSize.width, height: cellSize.height))
            }
        }
        let url = outDir.appendingPathComponent(name + ".png")
        XCTAssertNoThrow(try img.pngData()?.write(to: url))
        print("rendered \(url.path)")
    }

    func testAllThemesKurdish() {
        let all = ThemeCatalog.all
        XCTAssertEqual(all.count, 86)
        let size = CGSize(width: 390, height: 230)
        let cells = all.map { t in ("\(t.id)  \(t.name)", keyboardImage(theme: t, layout: "qwerty_kr_2", language: "kr", size: size)) }
        // several sheets so each image stays a reasonable size
        for (n, start) in stride(from: 0, to: cells.count, by: 24).enumerated() {
            sheet(Array(cells[start..<min(cells.count, start + 24)]), cellSize: size, columns: 4, name: "themes_\(n + 1)")
        }
    }

    func testLayouts() {
        let t = ThemeCatalog.forId("light")
        let size = CGSize(width: 390, height: 230)
        let ids = ["qwerty_kr_2", "qwerty_kr_extend", "qwerty_fa_2", "qwerty_en_2", "symbols_fa_1", "symbols_en_2",
                   "symbols_en_10", "symbols_en_13", "symbols_numbers"]
        let cells = ids.map { id in (id, keyboardImage(theme: t, layout: id, language: id.contains("_en") ? "en" : id.contains("fa") ? "fa" : "kr", size: size)) }
        sheet(cells, cellSize: size, columns: 3, name: "layouts")
    }

    func testPopupStyles() {
        let size = CGSize(width: 300, height: 220)
        var cells: [(String, UIImage)] = []
        for themeId in ["light", "pro_neon_cyan"] {
            let theme = ThemeCatalog.forId(themeId)
            for st in PressEffect.styles {
                let f = UIGraphicsImageRendererFormat(); f.scale = 2
                let img = UIGraphicsImageRenderer(size: size, format: f).image { ctx in
                    let c = ctx.cgContext
                    KeyPainter.drawBackground(c, theme: theme, size: size, d: 1)
                    let key = CGRect(x: 40, y: 160, width: 36, height: 50)
                    KeyPainter.drawKey(c, rect: key, theme: theme, kind: .letter, pressed: true, center: CGPoint(x: 0.2, y: 0.8),
                                       photo: false, keyAlpha: 255, d: 1)
                    PressEffect.drawBubble(c, style: st.id, theme: theme, bubble: CGRect(x: 30, y: 80, width: 56, height: 64),
                                           key: key, text: "ڤ", time: 0.3, d: 1)
                    let k2 = CGRect(x: 200, y: 160, width: 36, height: 50)
                    let items = ["ـ", "ـ3ـ", "ـ5ـ", "ـ10ـ"].enumerated().map { PressEffect.MenuItem(label: $0.element, code: -118 - $0.offset) }
                    let rects = (0..<4).map { CGRect(x: 120 + CGFloat($0) * 42, y: 40, width: 42, height: 46) }
                    PressEffect.drawMenu(c, style: st.id, theme: theme, panel: CGRect(x: 114, y: 34, width: 180, height: 58),
                                         items: items, itemRects: rects, selected: 2, key: k2, time: 0.3, d: 1)
                }
                cells.append(("\(themeId) / \(st.id)", img))
            }
        }
        sheet(cells, cellSize: size, columns: 4, name: "popup_styles")
    }

    func testThemePreviews() {
        let cells = ThemeCatalog.all.map { ($0.id, ThemePreview.image(theme: $0, size: CGSize(width: 160, height: 100), scale: 2)) }
        sheet(cells, cellSize: CGSize(width: 160, height: 100), columns: 8, name: "theme_previews")
    }
}
