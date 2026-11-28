import SwiftUI
import UIKit

/// Home screen: how to turn the keyboard on in iOS, why Full Access is needed,
/// a field to try it, the languages and a link to the feature guide.
struct GuideView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var testText = ""

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 40, weight: .regular))
                        .foregroundColor(.accentColor)
                        .frame(width: 76, height: 76)
                        .background(Circle().fill(Color.accentColor.opacity(0.12)))
                    Text("کیبورد هوشمند چندزبانه ماپریس")
                        .font(.title3.weight(.bold))
                        .multilineTextAlignment(.center)
                    Text("کُردی · فارسی · English")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section(header: Text("راه‌اندازی کیبورد")) {
                GuideStepRow(number: 1,
                             title: "افزودن کیبورد",
                             text: "به تنظیمات گوشی بروید:\nSettings › General › Keyboard › Keyboards › Add New Keyboard\n(تنظیمات › عمومی › صفحه‌کلید › صفحه‌کلیدها › افزودن صفحه‌کلید جدید)\nو از بخش کیبوردهای دیگر، «کیبورد ماپریس» را انتخاب کنید.")
                GuideStepRow(number: 2,
                             title: "روشن کردن «اجازه دسترسی کامل»",
                             text: "در همان فهرست روی «کیبورد ماپریس» بزنید و گزینه Allow Full Access (اجازه دسترسی کامل) را روشن کنید.")
                GuideStepRow(number: 3,
                             title: "انتخاب به عنوان کیبورد فعلی",
                             text: "در هر برنامه‌ای که کیبورد باز است، کلید 🌐 (کره) را نگه دارید و «کیبورد ماپریس» را انتخاب کنید.")
                Button {
                    AppInfo.openSystemSettings()
                } label: {
                    Label("ورود به تنظیمات", systemImage: "gear")
                        .font(.body.weight(.semibold))
                }
                Text("دکمه بالا صفحه این برنامه را در تنظیمات گوشی باز می‌کند؛ در آنجا «Keyboards» (صفحه‌کلیدها) را بزنید و هر دو کلید را روشن کنید.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Section(header: Text("چرا «اجازه دسترسی کامل» لازم است؟"),
                    footer: Text("کیبورد ماپریس هیچ چیزی را به اینترنت نمی‌فرستد. کلمات یادگرفته‌شده، کلیپ‌بورد و جمله‌های آماده فقط روی همین گوشی می‌مانند.")) {
                FullAccessReasonRow(icon: "iphone.radiowaves.left.and.right", text: "لرزش کوتاه هنگام لمس کلیدها")
                FullAccessReasonRow(icon: "speaker.wave.2", text: "صدای کلیک هنگام تایپ")
                FullAccessReasonRow(icon: "doc.on.clipboard", text: "تاریخچه کلیپ‌بورد: نگه داشتن متن‌هایی که کپی می‌کنید")
                FullAccessReasonRow(icon: "square.and.arrow.down", text: "ذخیره تنظیمات، جمله‌های آماده و کلمات یادگرفته‌شده از داخل کیبورد")
            }

            Section(header: Text("امتحان کنید")) {
                TextField("اینجا تایپ کنید و کیبورد را امتحان کنید…", text: $testText)
                    .padding(.vertical, 6)
            }

            Section(header: Text("زبان‌های کیبورد"),
                    footer: Text("انگلیسی همیشه فعال است. با نگه داشتن کلید فاصله بین زبان‌ها جابجا شوید.")) {
                ToggleRow(title: "فارسی", isOn: $model.langPersian)
                ToggleRow(title: "کُردی (سورانی)", summary: "کُردی سورانی با حروف ڕ ڵ ێ ۆ ڤ", isOn: $model.langKurdish)
            }

            Section {
                NavigationLink(destination: FeatureGuideView()) {
                    SettingsLinkLabel(title: "راهنمای استفاده از کیبورد",
                                      summary: "معرفی امکانات کیبورد",
                                      icon: "questionmark.circle",
                                      color: .blue)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("کیبورد ماپریس")
        .onAppear {
            if !AppSettings.shared.guideShown { AppSettings.shared.guideShown = true }
        }
    }
}

private struct GuideStepRow: View {
    let number: Int
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(PersianDigits.of(number))
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct FullAccessReasonRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.accentColor)
                .frame(width: 26)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Feature guide (port of MainActivityViewPager / GuidePagerAdapter, texts from guide.xml)

struct FeatureGuideView: View {
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(GuideContent.pages.indices, id: \.self) { i in
                    GuidePageView(index: i, page: GuideContent.pages[i])
                        .tag(i)
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .always))
            .indexViewStyle(PageIndexViewStyle(backgroundDisplayMode: .always))

            HStack {
                Button("قبلی") { withAnimation { page = max(0, page - 1) } }
                    .disabled(page == 0)
                Spacer()
                if page < GuideContent.pages.count - 1 {
                    Button("بعدی") { withAnimation { page += 1 } }
                        .font(.body.weight(.semibold))
                } else {
                    Button("پایان") { withAnimation { page = 0 } }
                        .font(.body.weight(.semibold))
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .navigationTitle("راهنمای استفاده")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct GuidePageView: View {
    let index: Int
    let page: GuideContent.Page

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: page.icon)
                    .font(.system(size: 34))
                    .foregroundColor(.accentColor)
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(Color.accentColor.opacity(0.12)))
                    .padding(.top, 16)
                Text("\(PersianDigits.of(index + 1)) از \(PersianDigits.of(GuideContent.pages.count))")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                Text(page.title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(page.tips.indices, id: \.self) { t in
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 7, height: 7)
                                .padding(.top, 7)
                            Text(page.tips[t])
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(UIColor.secondarySystemBackground)))
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 48)
        }
    }
}

enum GuideContent {
    struct Page {
        let icon: String
        let title: String
        let tips: [String]
    }

    static let pages: [Page] = [
        Page(icon: "keyboard", title: "به کیبورد ماپریس خوش آمدید", tips: [
            "کیبوردی برای کُردی سورانی، فارسی و انگلیسی، با پیش‌بینی کلمات و تایپ سوایپی.",
            "در صفحه «خانه» برنامه، کیبورد را در تنظیمات گوشی اضافه کنید و «اجازه دسترسی کامل» را روشن کنید.",
            "زبان‌های دلخواه را در همان صفحه روشن کنید. انگلیسی همیشه فعال است.",
            "در کادر «اینجا تایپ کنید» کیبورد را امتحان کنید.",
            "با دکمه «بعدی» پایین صفحه، بقیه امکانات را ببینید.",
        ]),
        Page(icon: "globe", title: "زبان‌ها و تغییر زبان", tips: [
            "کلید فاصله را کمی نگه دارید تا فهرست زبان‌ها بالای آن باز شود.",
            "انگشت را بدون برداشتن به سمت بالا، روی زبان دلخواه ببرید و رها کنید.",
            "تا انگشت را برندارید فهرست باز می‌ماند؛ حرکت کج یا به پهلو مشکلی ندارد.",
            "نام زبان فعلی همیشه روی کلید فاصله نوشته شده است.",
            "زبان‌ها را در صفحه خانه یا تنظیمات ← زبان‌ها روشن و خاموش کنید.",
        ]),
        Page(icon: "sparkles", title: "پیش‌بینی کلمات", tips: [
            "هنگام تایپ، کلمات پیشنهادی بالای کیبورد نمایش داده می‌شود؛ کلمه وسط بهترین حدس است.",
            "با لمس هر پیشنهاد، کلمه کامل و یک فاصله اضافه می‌شود.",
            "کیبورد کلماتی را که تایپ می‌کنید یاد می‌گیرد و کلمه بعدی را هم پیشنهاد می‌دهد. این اطلاعات فقط روی گوشی خودتان می‌ماند.",
            "کلمه‌ای که در گیومه آمده همان چیزی است که تایپ کرده‌اید؛ اگر آن را بزنید، کیبورد یادش می‌گیرد.",
            "برای حذف کلمه‌ای که اشتباه یاد گرفته شده، انگشت را روی آن نگه دارید.",
            "با نگه داشتن کلید پایین سمت چپ (ایموجی)، نوار پیشنهاد و نوار ابزار پنهان یا دوباره نمایش داده می‌شود.",
        ]),
        Page(icon: "scribble", title: "تایپ سوایپی", tips: [
            "انگشت را روی حرف اول کلمه بگذارید و بدون برداشتن، روی حروف بعدی بکشید.",
            "انگشت را بردارید تا کلمه نوشته شود؛ یک خط رنگی مسیر انگشت را نشان می‌دهد.",
            "حدس‌های دیگر در نوار پیشنهاد می‌آیند؛ با لمس هر کدام، کلمه عوض می‌شود.",
            "برای انگلیسی، فارسی و کُردی کار می‌کند.",
            "در تنظیمات ← پیش‌بینی کلمات و تایپ سوایپی می‌توانید آن را خاموش کنید.",
        ]),
        Page(icon: "arrow.left.and.right", title: "جابجایی مکان‌نما با کلید فاصله", tips: [
            "انگشت را روی کلید فاصله بگذارید و به چپ یا راست بکشید؛ مکان‌نما حرف به حرف جابجا می‌شود.",
            "با این کار بدون لمس متن، اشتباه‌ها را راحت اصلاح کنید.",
            "سرعت جابجایی را در تنظیمات ← حرکات کلید فاصله تغییر دهید.",
            "فلش‌های نوار ابزار هم مکان‌نما را یک حرف جابجا می‌کنند.",
        ]),
        Page(icon: "textformat.size", title: "حروف بیشتر روی هر کلید", tips: [
            "بعضی کلیدها حرف دوم دارند که کوچک در گوشه کلید دیده می‌شود.",
            "انگشت را روی کلید نگه دارید تا گزینه‌ها بالای آن باز شوند؛ روی گزینه دلخواه بکشید و رها کنید.",
            "در فارسی و کُردی با دو بار زدن سریع هم حرف دوم تایپ می‌شود؛ مثلاً د ← ذ یا ر ← ڕ.",
            "برای کُردی می‌توانید «چیدمان کامل کُردی» را روشن کنید تا هر حرف کلید جدا داشته باشد.",
            "حرف بزرگ انگلیسی: یک بار Shift. برای قفل حروف بزرگ، Shift را نگه دارید.",
        ]),
        Page(icon: "number", title: "اعداد و نمادها", tips: [
            "با کلید \u{200E}?123\u{200E} به صفحه نمادها بروید و با ABC برگردید.",
            "در فیلدهای عدد و شماره تلفن، صفحه اعداد خودکار باز می‌شود و با دکمه پایین چپ به حروف همان زبان برمی‌گردید.",
            "روی کلیدهای صفحه اعداد هم گزینه‌های بیشتر هست؛ مثلاً اعداد فارسی، × ÷ و پرانتزهای دیگر.",
            "کلید «؟!» آخرین نمادی را که انتخاب کرده‌اید تکرار می‌کند؛ نگه داشتنش نمادهای بیشتر، کلیپ‌بورد و جمله‌های آماده را نشان می‌دهد.",
        ]),
        Page(icon: "slider.horizontal.3", title: "نوار ابزار", tips: [
            "نوار بالای کیبورد ابزارهایی مثل جمله‌های آماده، انتخاب همه، کپی، جابجایی مکان‌نما، برش، چسباندن و تنظیمات دارد.",
            "هنگام تایپ، نوار پیشنهاد جای نوار ابزار را می‌گیرد؛ برای دیدن دوباره ابزارها دکمه ☰ را بزنید.",
            "دکمه‌های جمله‌های آماده و تنظیمات را می‌توانید در تنظیمات ← ظاهر و تم پنهان کنید.",
        ]),
        Page(icon: "text.bubble", title: "جمله‌های آماده", tips: [
            "متن‌هایی که زیاد تایپ می‌کنید را یک بار ذخیره کنید؛ مثلاً شماره کارت یا آدرس.",
            "در زبانه «جمله‌های آماده» همین برنامه، یا دکمه جمله‌های آماده نوار ابزار، با + یک جمله بسازید: یک عنوان (مثلاً «بانک ملی») و یک مقدار (مثلاً شماره کارت).",
            "با جستجوی عنوان، جمله را سریع پیدا کنید.",
            "در کیبورد با لمس جمله انتخاب کنید: «فقط مقدار» یا «عنوان و مقدار».",
            "برای ویرایش یا حذف، جمله را به کنار بکشید.",
        ]),
        Page(icon: "person.crop.circle", title: "فرستادن مخاطب", tips: [
            "دکمه مخاطبین (آدمک) را در نوار ابزار بزنید.",
            "نام یا شماره را جستجو کنید و روی مخاطب بزنید.",
            "انتخاب کنید چه فرستاده شود: یکی از شماره‌ها، «نام و شماره» یا «کارت کامل» با همه شماره‌ها و ایمیل‌ها.",
            "متن مستقیم در همان جایی که تایپ می‌کردید نوشته می‌شود.",
        ]),
        Page(icon: "face.smiling", title: "ایموجی و کلیپ‌بورد", tips: [
            "کلید پایین سمت چپ صفحه ایموجی را باز می‌کند؛ ایموجی‌ها دسته‌بندی شده‌اند و ایموجی‌های اخیر در اولین دسته هستند.",
            "با ABC به حروف برگردید.",
            "متن‌هایی که کپی می‌کنید، وقتی کیبورد باز است و «اجازه دسترسی کامل» روشن است، در کلیپ‌بورد کیبورد ذخیره می‌شوند.",
            "با لمس هر مورد در کلیپ‌بورد، آن متن تایپ می‌شود.",
        ]),
        Page(icon: "paintpalette", title: "تم و تنظیمات", tips: [
            "زبانه «تم»: ۴۸ تم ساده و ۳۸ تم حرفه‌ای، هر کدام روشن و تیره؛ با یک لمس تم عوض می‌شود.",
            "تم پاپ‌آپ: حرفی که می‌زنید با پرتو نور، رعد و برق، تابش نور، گوی پلاسما یا هولوگرام نمایش داده می‌شود (تنظیمات ← ظاهر و تم ← تم پاپ‌آپ).",
            "در همان بخش: اندازه حروف، نمایش حرف بالای انگشت هنگام تایپ و عکس دلخواه برای پس‌زمینه.",
            "صدا و لرزش، زبان‌ها، ضربه دوتایی و حرکات کلید فاصله هم در تنظیمات هستند.",
        ]),
    ]
}
