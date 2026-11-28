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
        }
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
