import SwiftUI
import UIKit

/// Port of ImePreferences / ime_preferences.xml: a root list with one page per Android sub-screen.
struct SettingsView: View {

    var body: some View {
        RTLForm {
            FormSection {
                NavigationLink(destination: LookSettingsView()) {
                    SettingsLinkLabel(title: "ظاهر و تم",
                                      summary: "تم کیبورد، اندازه حروف، نمایش کلید هنگام تایپ، عکس پس‌زمینه",
                                      icon: "paintpalette", color: .purple)
                }
                NavigationLink(destination: PredictionSettingsView()) {
                    SettingsLinkLabel(title: "پیش‌بینی کلمات و تایپ سوایپی",
                                      summary: "پیشنهاد کلمه برای کُردی، فارسی و انگلیسی؛ تایپ با کشیدن انگشت روی حروف",
                                      icon: "sparkles", color: .orange)
                }
                NavigationLink(destination: SpaceSettingsView()) {
                    SettingsLinkLabel(title: "حرکات کلید فاصله",
                                      summary: "جابجایی مکان‌نما و تغییر زبان با کلید فاصله",
                                      icon: "keyboard", color: .gray)
                }
                NavigationLink(destination: LanguageSettingsView()) {
                    SettingsLinkLabel(title: "زبان‌ها",
                                      summary: "فارسی و کُردی، چیدمان کُردی و ضربه دوتایی",
                                      icon: "globe", color: .blue)
                }
                NavigationLink(destination: FeedbackSettingsView()) {
                    SettingsLinkLabel(title: "صدا و لرزش",
                                      summary: "صدای کلیک و لرزش هنگام لمس کلیدها",
                                      icon: "speaker.wave.2", color: .pink)
                }
                NavigationLink(destination: PanelsSettingsView()) {
                    SettingsLinkLabel(title: "اندازه متن پنجره‌ها",
                                      summary: "اندازه متن کلیپ‌بورد و جمله‌های آماده در کیبورد",
                                      icon: "textformat.size", color: .green)
                }
            }

            FormSection(header: Text("راهنما و درباره")) {
                NavigationLink(destination: FeatureGuideView()) {
                    SettingsLinkLabel(title: "راهنمای استفاده از کیبورد",
                                      summary: "آموزش همه امکانات کیبورد",
                                      icon: "questionmark.circle", color: .teal15)
                }
                Button {
                    AppInfo.openSystemSettings()
                } label: {
                    SettingsLinkLabel(title: "فعال کردن کیبورد و دسترسی کامل",
                                      summary: "باز کردن تنظیمات گوشی برای این برنامه",
                                      icon: "gear", color: .gray)
                }
                .foregroundColor(.primary)
                AboutRow()
            }
        }
        .navigationTitle("تنظیمات کیبورد")
    }
}

private extension Color {
    /// teal exists only from iOS 15 as `Color.teal`; keep one place for it
    static var teal15: Color { Color(UIColor.systemTeal) }
}

private struct AboutRow: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: "info.circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.indigo15))
                VStack(alignment: .leading, spacing: 2) {
                    Text("کیبورد هوشمند چندزبانه ماپریس")
                    Text("نسخه نرم افزار: \(AppInfo.version)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Text("گروه نرم‌افزاری ماپریس · مسعود فریدی")
                .font(.caption)
                .foregroundColor(.secondary)
            if let mail = URL(string: "mailto:masoud3faridi@gmail.com") {
                Link("masoud3faridi@gmail.com", destination: mail)
                    .font(.caption)
            }
        }
        .padding(.vertical, 4)
    }
}

private extension Color {
    static var indigo15: Color { Color(UIColor.systemIndigo) }
}

// MARK: - Look (theme, preview, background photo, toolbar)

struct LookSettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    private var theme: KeyboardTheme { ThemeCatalog.forId(model.themeId) }
    private var popupStyleName: String {
        PressEffect.styles.first(where: { $0.id == model.popupStyle })?.name ?? model.popupStyle
    }
    private var hasPhoto: Bool { FileManager.default.fileExists(atPath: AppSettings.backgroundPhotoURL.path) }

    var body: some View {
        RTLForm {
            FormSection(header: Text("تم")) {
                NavigationLink(destination: ThemePickerView()) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("انتخاب تم کیبورد")
                            Text(theme.name)
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Image(uiImage: ThemePreviewCache.shared.image(for: theme, size: ThemePickerView.previewSize))
                            .resizable()
                            .aspectRatio(ThemePickerView.previewSize.width / ThemePickerView.previewSize.height,
                                         contentMode: .fit)
                            .frame(height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                }
                SliderRow(title: "اندازه حروف روی کلیدها", value: $model.fontSizePercent,
                          range: 50...150, step: 5, display: PersianDigits.percent)
                SliderRow(title: "ارتفاع کیبورد", value: $model.keyboardHeightPercent,
                          range: 70...140, step: 5, display: PersianDigits.percent)
            }

            FormSection(header: Text("نمایش کلید هنگام تایپ")) {
                ToggleRow(title: "نمایش حرف بالای انگشت",
                          summary: "هنگام لمس هر کلید، حرف آن بزرگ بالای انگشت نمایش داده می‌شود",
                          isOn: $model.showPreview)
                NavigationLink(destination: PopupStyleView()) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تم پاپ‌آپ")
                        Text(popupStyleName)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                .disabled(!model.showPreview)
                ToggleRow(title: "فاصله نمایش کلید از انگشت",
                          summary: "پنجره نمایش کلید و پنجره نگه داشتن کمی بالاتر از انگشت باز شود",
                          isOn: $model.previewGap)
                    .disabled(!model.showPreview)
            }

            FormSection(header: Text("عکس پس‌زمینه"),
                    footer: Text(model.photoBackground && !hasPhoto
                                 ? "هنوز عکسی انتخاب نشده است؛ تا انتخاب عکس، رنگ تم نمایش داده می‌شود."
                                 : "")) {
                ToggleRow(title: "استفاده از عکس دلخواه",
                          summary: "به جای رنگ تم، عکس انتخابی شما پشت کلیدها نمایش داده می‌شود",
                          isOn: $model.photoBackground)
                NavigationLink(destination: BackgroundPhotoView()) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("انتخاب عکس")
                        Text("یک عکس از گالری انتخاب کنید")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                SliderRow(title: "میزان پررنگی کلیدها روی عکس", value: $model.keyOpacityPercent,
                          range: 40...220, step: 5, display: BackgroundPhotoView.opacityText)
                    .disabled(!model.photoBackground)
            }

            FormSection(header: Text("نوار ابزار")) {
                ToggleRow(title: "پنهان کردن دکمه جمله‌های آماده",
                          summary: "دکمه سمت چپ نوار ابزار نمایش داده نشود",
                          isOn: $model.hideReadyButton)
                ToggleRow(title: "پنهان کردن دکمه تنظیمات",
                          summary: "دکمه چرخ‌دنده نوار ابزار نمایش داده نشود",
                          isOn: $model.hideSettingsButton)
            }
        }
        .navigationTitle("ظاهر و تم")
    }
}

// MARK: - Prediction and swipe

struct PredictionSettingsView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var confirmClear = false
    @State private var cleared = false

    var body: some View {
        RTLForm {
            FormSection(footer: Text("نکته: با نگه داشتن کلید پایین سمت چپ (ایموجی)، نوار پیش‌بینی و ابزار پنهان یا نمایش داده می‌شود")) {
                ToggleRow(title: "پیش‌بینی کلمات",
                          summary: "هنگام تایپ، کلمات پیشنهادی بالای کیبورد نمایش داده شوند",
                          isOn: $model.prediction)
                SliderRow(title: "تعداد کلمات پیشنهادی", value: $model.suggestCount, range: 3...6)
                    .disabled(!model.prediction)
                ToggleRow(title: "تایپ سوایپی (کشیدن انگشت)",
                          summary: "انگشت را روی حرف اول نگه دارید و بدون برداشتن روی حروف کلمه بکشید",
                          isOn: $model.swipe)
                ToggleRow(title: "فاصله خودکار",
                          summary: "بعد از انتخاب کلمه پیشنهادی یا سوایپ، یک فاصله اضافه شود",
                          isOn: $model.autoSpace)
            }

            FormSection(footer: Text(cleared ? "کلمات یادگرفته‌شده پاک شدند"
                                         : "کیبورد کلماتی را که تایپ می‌کنید فقط روی همین گوشی ذخیره می‌کند")) {
                Button(role: .destructive) {
                    confirmClear = true
                } label: {
                    Label("پاک کردن کلمات یادگرفته‌شده", systemImage: "trash")
                }
            }
        }
        .navigationTitle("پیش‌بینی کلمات")
        .alert("پاک کردن کلمات یادگرفته‌شده", isPresented: $confirmClear) {
            Button("پاک کردن", role: .destructive) { clearHistory() }
            Button("لغو", role: .cancel) { }
        } message: {
            Text("همه کلماتی که کیبورد از تایپ شما یاد گرفته پاک می‌شوند. این کار برگشت‌پذیر نیست.")
        }
    }

    private func clearHistory() {
        // the keyboard's PredictionEngine keeps one file per language: history_<lang>.txt
        for lang in ["en", "fa", "ckb"] {
            try? FileManager.default.removeItem(at: AppSettings.containerURL.appendingPathComponent("history_\(lang).txt"))
        }
        // tell an open keyboard to drop what it holds in memory too
        AppSettings.shared.defaults.set(Date().timeIntervalSince1970, forKey: "history_cleared_at")
        AppSettings.notifyChanged()
        cleared = true
    }
}

// MARK: - Space bar

struct SpaceSettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        RTLForm {
            FormSection(header: Text("حرکات کلید فاصله")) {
                ToggleRow(title: "جابجایی مکان‌نما با کشیدن روی فاصله",
                          summary: "انگشت را روی کلید فاصله به چپ و راست بکشید",
                          isOn: $model.spaceCursor)
                SliderRow(title: "حساسیت جابجایی مکان‌نما", value: $model.spaceCursorSpeed, range: 1...10)
                    .disabled(!model.spaceCursor)
                ToggleRow(title: "تغییر زبان با نگه داشتن فاصله",
                          summary: "فاصله را نگه دارید، روی زبان دلخواه بکشید و رها کنید",
                          isOn: $model.spaceLang)
                SliderRow(title: "مدت نگه داشتن برای نمایش زبان‌ها (میلی‌ثانیه)", value: $model.spaceHoldMs,
                          range: 250...1000, step: 50)
                    .disabled(!model.spaceLang)
            }
        }
        .navigationTitle("حرکات کلید فاصله")
    }
}

// MARK: - Languages

struct LanguageSettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        RTLForm {
            FormSection(header: Text("زبان‌های فعال"), footer: Text("انگلیسی همیشه فعال است")) {
                ToggleRow(title: "فارسی", isOn: $model.langPersian)
                ToggleRow(title: "کُردی (سورانی)", summary: "کُردی سورانی با حروف ڕ ڵ ێ ۆ ڤ", isOn: $model.langKurdish)
            }

            FormSection(header: Text("کُردی")) {
                ToggleRow(title: "چیدمان کامل کُردی",
                          summary: "همه حروف کُردی هر کدام کلید جدا داشته باشند (بدون نیاز به ضربه دوتایی)",
                          isOn: $model.kurdishExtended)
                    .disabled(!model.langKurdish)
                ToggleRow(title: "رفع مشکل نچسبیدن ڵ و ێ",
                          summary: "فقط اگر در برنامه‌ای حروف ڵ و ێ جدا از هم دیده می‌شوند روشن کنید (مشکل فونت بعضی برنامه‌ها)",
                          isOn: $model.kurdishJoinVav)
                    .disabled(!model.langKurdish)
            }

            FormSection(header: Text("ضربه دوتایی")) {
                ToggleRow(title: "ضربه دوتایی در فارسی",
                          summary: "با دو بار زدن سریع، حرف دوم کلید تایپ می‌شود (مثلاً د ← ذ)",
                          isOn: $model.doubleTapPersian)
                ToggleRow(title: "ضربه دوتایی در کُردی",
                          summary: "با دو بار زدن سریع، حرف دوم کلید تایپ می‌شود (مثلاً ر ← ڕ)",
                          isOn: $model.doubleTapKurdish)
                SliderRow(title: "فرصت ضربه دوم (میلی‌ثانیه)", value: $model.doubleTapMs,
                          range: 150...700, step: 25)
                    .disabled(!model.doubleTapPersian && !model.doubleTapKurdish)
            }
        }
        .navigationTitle("زبان‌ها")
    }
}

// MARK: - Sound and vibration

struct FeedbackSettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        RTLForm {
            FormSection(header: Text("صدا و لرزش"),
                    footer: Text("لرزش و صدای کلیک فقط وقتی کار می‌کنند که «اجازه دسترسی کامل» (Allow Full Access) برای کیبورد روشن باشد.")) {
                ToggleRow(title: "لرزش", summary: "لرزش کوتاه هنگام لمس کلید", isOn: $model.vibrate)
                SliderRow(title: "شدت لرزش", value: $model.vibrateStrength, range: 10...100, step: 5,
                          display: PersianDigits.percent)
                    .disabled(!model.vibrate)
                ToggleRow(title: "صدای کلیک", summary: "پخش صدا هنگام تایپ", isOn: $model.sound)
                SliderRow(title: "بلندی صدای کلیک", value: $model.soundVolume, range: 10...100, step: 5,
                          display: PersianDigits.percent)
                    .disabled(!model.sound)
            }
            FormSection {
                Button {
                    AppInfo.openSystemSettings()
                } label: {
                    Label("ورود به تنظیمات", systemImage: "gear")
                }
            }
        }
        .navigationTitle("صدا و لرزش")
    }
}

// MARK: - Text size of the keyboard's panels

struct PanelsSettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        RTLForm {
            FormSection(header: Text("اندازه متن پنجره‌ها")) {
                SliderRow(title: "کلیپ‌بورد", value: $model.clipboardFont, range: 40...100)
                sample(size: model.clipboardFont)
                SliderRow(title: "جمله‌های آماده", value: $model.readyFont, range: 40...100)
                sample(size: model.readyFont)
            }
        }
        .navigationTitle("اندازه متن پنجره‌ها")
    }

    /// The panels scale their text with this value (72 = normal).
    private func sample(size: Int) -> some View {
        Text("نمونه متن · Sample")
            .font(.system(size: 16 * CGFloat(size) / 72))
            .foregroundColor(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}
