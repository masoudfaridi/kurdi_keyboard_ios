import SwiftUI
import UIKit

// MARK: - Persian digits

enum PersianDigits {
    /// 123 -> "۱۲۳"
    static func of(_ n: Int) -> String {
        String(String(n).map { c -> Character in
            if c.isASCII, let d = c.wholeNumberValue, let scalar = Unicode.Scalar(UInt32(0x06F0 + d)) {
                return Character(scalar)
            }
            return c
        })
    }

    /// 100 -> "۱۰۰٪"
    static func percent(_ n: Int) -> String { of(n) + "٪" }
}

// MARK: - Rows

/// A switch with a title and an optional grey explanation (like Android CheckBoxPreference).
struct ToggleRow: View {
    let title: String
    var summary: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let summary = summary {
                    Text(summary)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// A slider over an Int setting (like Android SeekBarPreference).
struct SliderRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var display: (Int) -> String = PersianDigits.of

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(display(value))
                    .font(.body.monospacedDigit())
                    .foregroundColor(.secondary)
            }
            Slider(value: doubleValue,
                   in: Double(range.lowerBound)...Double(range.upperBound),
                   step: Double(max(1, step)))
        }
        .padding(.vertical, 4)
    }

    private var doubleValue: Binding<Double> {
        Binding<Double>(
            get: { Double(min(max(value, range.lowerBound), range.upperBound)) },
            set: { newValue in
                let v = Int(newValue.rounded())
                value = min(max(v, range.lowerBound), range.upperBound)
            })
    }
}

/// Icon + title + summary, used for the links of the settings root (like Android sub-screens).
struct SettingsLinkLabel: View {
    let title: String
    let summary: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            // "forward" chevron: points left in this right-to-left app
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundColor(Color(UIColor.tertiaryLabel))
        }
        .foregroundColor(.primary)
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }
}

/// A short message that floats at the bottom of a screen for a moment.
struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.8)))
            .padding(.bottom, 24)
            .transition(.opacity)
    }
}

// MARK: - Theme previews

/// Rendered theme pictures, so scrolling the picker does not redraw every card.
final class ThemePreviewCache {
    static let shared = ThemePreviewCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(for theme: KeyboardTheme, size: CGSize) -> UIImage {
        let key = "\(theme.id)|\(Int(size.width))x\(Int(size.height))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let img = ThemePreview.image(theme: theme, size: size, scale: UIScreen.main.scale)
        cache.setObject(img, forKey: key)
        return img
    }
}

// MARK: - Misc

enum AppInfo {
    static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        return v
    }

    static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}

// MARK: - RTL-safe form (replaces List / Form)

/// Grouped "settings" page drawn with plain SwiftUI (ScrollView + cards).
/// List / Form are UIKit-backed: on a phone set to an LTR language their cells came out mirrored
/// (text reversed) in this right-to-left app, so every screen uses this instead.
struct RTLForm<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { content }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
    }
}

/// One rounded card of rows with an optional header and footer, like an inset-grouped Section.
struct FormSection<Content: View>: View {
    private let header: Text?
    private let footer: Text?
    private let content: Content

    init(header: Text? = nil, footer: Text? = nil, @ViewBuilder content: () -> Content) {
        self.header = header
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let h = header {
                h.font(.footnote).foregroundColor(.secondary).padding(.horizontal, 16)
            }
            _VariadicView.Tree(DividedRows()) { content }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(UIColor.secondarySystemGroupedBackground)))
            if let f = footer {
                f.font(.footnote).foregroundColor(.secondary).padding(.horizontal, 16)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Lays out the rows of a FormSection with thin separators between them.
private struct DividedRows: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(children) { child in
                child
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                if child.id != last {
                    Divider().padding(.leading, 16)
                }
            }
        }
    }
}
