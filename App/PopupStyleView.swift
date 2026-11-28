import SwiftUI
import UIKit

/// Port of PopupStyleActivity: how the pressed letter is shown above the finger.
/// Every style is previewed in the colors of the current theme; the chosen one is animated.
struct PopupStyleView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var testText = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]
    private var theme: KeyboardTheme { ThemeCatalog.forId(model.themeId) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 10) {
                    ToggleRow(title: "نمایش حرف بالای انگشت",
                              summary: "اگر خاموش باشد، هنگام تایپ هیچ پاپ‌آپی دیده نمی‌شود",
                              isOn: $model.showPreview)
                    Divider()
                    ToggleRow(title: "فاصله نمایش کلید از انگشت",
                              summary: "پنجره نمایش کلید و پنجره نگه داشتن کمی بالاتر از انگشت باز شود",
                              isOn: $model.previewGap)
                        .disabled(!model.showPreview)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(UIColor.secondarySystemBackground)))

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(PressEffect.styles, id: \.id) { style in
                        Button {
                            pick(style.id)
                        } label: {
                            PopupStyleCard(style: style, theme: theme, selected: style.id == model.popupStyle)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .disabled(!model.showPreview)
                .opacity(model.showPreview ? 1 : 0.45)

                TextField("اینجا تایپ کنید و کیبورد را امتحان کنید…", text: $testText)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            .padding(16)
        }
        .navigationTitle("تم پاپ‌آپ")
    }

    private func pick(_ id: String) {
        guard id != model.popupStyle else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        model.popupStyle = id     // saved + AppSettings.notifyChanged() by SettingsModel
    }
}

struct PopupStyleCard: View {
    let style: PressEffect.Style
    let theme: KeyboardTheme
    let selected: Bool

    @State private var start = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            preview
                .aspectRatio(PopupStylePreview.size.width / PopupStylePreview.size.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.25),
                                lineWidth: selected ? 3 : 1)
                )
            HStack(spacing: 4) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.accentColor)
                }
                Text(style.name)
                    .font(Font.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundColor(selected ? Color.accentColor : Color.primary)
            }
            if let desc = PopupStylePreview.descriptions[style.id] {
                Text(desc)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var preview: some View {
        if selected && PressEffect.isAnimated(PressEffect.resolve(style.id, theme: theme)) {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { context in
                Image(uiImage: PopupStylePreview.render(
                    style: style.id, theme: theme, size: PopupStylePreview.size,
                    time: context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: PopupStylePreview.cycle)))
                    .resizable()
            }
        } else {
            Image(uiImage: PopupStylePreview.cached(style: style.id, theme: theme))
                .resizable()
        }
    }
}

/// Draws three keys of the theme, the middle one pressed, with the popup bubble above it.
enum PopupStylePreview {
    static let size = CGSize(width: 170, height: 150)
    /// seconds of one animation loop of the selected card
    static let cycle: TimeInterval = 1.7
    /// moment of the press shown on the still pictures
    static let stillTime: TimeInterval = 0.45

    private static let labels = ["پ", "ب", "ا"]
    private static let cache = NSCache<NSString, UIImage>()

    /// Texts of res/values/strings.xml popup_style_descs, by PressEffect style id.
    static let descriptions: [String: String] = [
        "auto": "هماهنگ با تم: پرتو نور در تم‌های حرفه‌ای تیره، ساده در بقیه",
        "simple": "یک مستطیل ساده، مثل قبل",
        "beam": "پرتوی مثلثی نور از کلید تا حرف",
        "lightning": "صاعقه و جرقه از کلید تا حرف",
        "radiance": "پرتوهای چرخان نور و موج ضربه",
        "plasma": "گوی انرژی پر از رشته‌های برق",
        "hologram": "تصویر سه‌بعدی با خطوط اسکن",
    ]

    static func cached(style: String, theme: KeyboardTheme) -> UIImage {
        let key = "\(style)|\(theme.id)" as NSString
        if let img = cache.object(forKey: key) { return img }
        let img = render(style: style, theme: theme, size: size, time: stillTime)
        cache.setObject(img, forKey: key)
        return img
    }

    static func render(style: String, theme: KeyboardTheme, size: CGSize, time: TimeInterval) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let c = ctx.cgContext
            let d: CGFloat = 1
            KeyPainter.drawBackground(c, theme: theme, size: size, d: d)

            let pad: CGFloat = 7, gap: CGFloat = 5
            let kh = size.height * 0.25
            let kw = (size.width - 2 * pad - 2 * gap) / 3
            let ky = size.height - pad - kh
            var keyRect = CGRect.zero
            for i in 0..<3 {
                let rect = CGRect(x: pad + CGFloat(i) * (kw + gap), y: ky, width: kw, height: kh)
                if i == 1 { keyRect = rect }
                let center = CGPoint(x: rect.midX / size.width, y: rect.midY / size.height)
                let shift = KeyPainter.drawKey(c, rect: rect, theme: theme, kind: .letter, pressed: i == 1,
                                               center: center, photo: false, keyAlpha: 255, d: d)
                drawLabel(labels[i], in: rect.offsetBy(dx: 0, dy: shift), fontSize: kh * 0.45,
                          color: KeyPainter.labelColor(theme, kind: .letter))
            }

            let resolved = PressEffect.resolve(style, theme: theme)
            let bw = kw * 1.3, bh = kh * 1.35
            let by = max(5, keyRect.minY - bh - 14)
            let bubble = CGRect(x: keyRect.midX - bw / 2, y: by, width: bw, height: bh)
            c.saveGState()
            PressEffect.drawBubble(c, style: resolved, theme: theme, bubble: bubble, key: keyRect,
                                   text: labels[1], time: time, d: d)
            c.restoreGState()
        }
    }

    private static func drawLabel(_ text: String, in rect: CGRect, fontSize: CGFloat, color: UIColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize),
            .foregroundColor: color,
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let ts = s.size()
        s.draw(at: CGPoint(x: rect.midX - ts.width / 2, y: rect.midY - ts.height / 2))
    }
}
