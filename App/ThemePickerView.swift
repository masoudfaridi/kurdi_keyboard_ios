import SwiftUI
import UIKit

/// Port of ThemePickerActivity: every theme drawn as a small keyboard, plain and pro groups,
/// each split in light and dark. A tap saves the theme at once.
struct ThemePickerView: View {
    @EnvironmentObject private var model: SettingsModel

    /// size the previews are rendered at (the cards scale them to the grid width)
    static let previewSize = CGSize(width: 180, height: 120)

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    private var currentId: String { ThemeCatalog.forId(model.themeId).id }
    private var plainThemes: [KeyboardTheme] { ThemeCatalog.all.filter { !$0.isPro } }
    private var proThemes: [KeyboardTheme] { ThemeCatalog.all.filter { $0.isPro } }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    group(title: "🎨  تم‌های ساده (\(PersianDigits.of(plainThemes.count)))", themes: plainThemes)
                    group(title: "✨  تم‌های حرفه‌ای (\(PersianDigits.of(proThemes.count)))", themes: proThemes)
                }
                .padding(16)
            }
            .onAppear {
                let id = currentId
                DispatchQueue.main.async {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
        .navigationTitle("تم کیبورد")
    }

    @ViewBuilder
    private func group(title: String, themes: [KeyboardTheme]) -> some View {
        let light = themes.filter { !$0.isDark }
        let dark = themes.filter { $0.isDark }
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.weight(.bold))
            if !light.isEmpty {
                subsection(title: "☀️  روشن (\(PersianDigits.of(light.count)))", themes: light)
            }
            if !dark.isEmpty {
                subsection(title: "🌙  تیره (\(PersianDigits.of(dark.count)))", themes: dark)
            }
        }
    }

    private func subsection(title: String, themes: [KeyboardTheme]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(themes, id: \.id) { theme in
                    Button {
                        pick(theme)
                    } label: {
                        ThemeCard(theme: theme, selected: theme.id == currentId, size: Self.previewSize)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .id(theme.id)
                }
            }
        }
    }

    private func pick(_ theme: KeyboardTheme) {
        guard theme.id != currentId else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        // SettingsModel writes AppSettings.themeId and calls AppSettings.notifyChanged()
        model.themeId = theme.id
    }
}

/// One theme: its preview picture and its name, with a check mark when chosen.
struct ThemeCard: View {
    let theme: KeyboardTheme
    let selected: Bool
    let size: CGSize

    var body: some View {
        VStack(spacing: 6) {
            Image(uiImage: ThemePreviewCache.shared.image(for: theme, size: size))
                .resizable()
                .aspectRatio(size.width / size.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.25),
                                lineWidth: selected ? 3 : 1)
                )
                .overlay(checkBadge, alignment: .topLeading)
            HStack(spacing: 4) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.accentColor)
                }
                Text(theme.name)
                    .font(Font.footnote.weight(selected ? .semibold : .regular))
                    .foregroundColor(selected ? Color.accentColor : Color.primary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(theme.name))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
    }

    @ViewBuilder
    private var checkBadge: some View {
        if selected {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22))
                .foregroundColor(.accentColor)
                .background(Circle().fill(Color.white).padding(3))
                .padding(6)
        }
    }
}
