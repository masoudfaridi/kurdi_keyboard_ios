import SwiftUI
import UIKit
import PhotosUI
import ImageIO

/// Port of ImagePickerActivity: pick a photo for the keyboard background, set how strong the
/// keys are drawn over it, or remove it. The photo is downscaled and saved as JPEG in the
/// App Group container, where the keyboard reads it.
struct BackgroundPhotoView: View {
    @EnvironmentObject private var model: SettingsModel

    @State private var photo: UIImage? = BackgroundPhoto.load()
    @State private var showPicker = false
    @State private var working = false
    @State private var errorText: String?
    @State private var confirmRemove = false

    private var theme: KeyboardTheme { ThemeCatalog.forId(model.themeId) }

    /// keyOpacityPercent is the key alpha (40...255 on Android), shown as a percentage
    static func opacityText(_ value: Int) -> String {
        PersianDigits.percent(Int((Double(min(max(value, 40), 255)) / 255.0 * 100).rounded()))
    }

    var body: some View {
        Form {
            Section {
                previewCard
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }

            Section(footer: Text("لطفا از عکس با حجم کم استفاده کنید. عکس کوچک‌شده (حداکثر ۱۶۰۰ پیکسل) فقط روی همین گوشی ذخیره می‌شود.")) {
                ToggleRow(title: "استفاده از عکس دلخواه",
                          summary: "به جای رنگ تم، عکس انتخابی شما پشت کلیدها نمایش داده می‌شود",
                          isOn: $model.photoBackground)
                    .disabled(photo == nil)
                Button {
                    showPicker = true
                } label: {
                    HStack {
                        Label(photo == nil ? "انتخاب عکس" : "تغییر عکس", systemImage: "photo.on.rectangle")
                        Spacer()
                        if working { ProgressView() }
                    }
                }
                .disabled(working)
                if photo != nil {
                    Button(role: .destructive) {
                        confirmRemove = true
                    } label: {
                        Label("حذف عکس", systemImage: "trash")
                    }
                    .alert("حذف عکس پس‌زمینه؟", isPresented: $confirmRemove) {
                        Button("حذف", role: .destructive) { removePhoto() }
                        Button("لغو", role: .cancel) { }
                    } message: {
                        Text("عکس از کیبورد حذف می‌شود و رنگ تم دوباره نمایش داده می‌شود.")
                    }
                }
            }

            Section(header: Text("میزان پررنگی کلیدها روی عکس")) {
                SliderRow(title: "پررنگی کلیدها", value: $model.keyOpacityPercent,
                          range: 40...220, step: 5, display: BackgroundPhotoView.opacityText)
            }
        }
        .navigationTitle("عکس پس‌زمینه")
        .sheet(isPresented: $showPicker) {
            PhotoPicker { provider in
                showPicker = false
                guard let provider = provider else { return }
                working = true
                BackgroundPhoto.importImage(from: provider) { image in
                    working = false
                    guard let image = image else {
                        errorText = "عکسی انتخاب نشد"
                        return
                    }
                    photo = image
                    if model.photoBackground {
                        AppSettings.notifyChanged()      // same setting, new file: let the keyboard reload it
                    } else {
                        model.photoBackground = true     // saves + notifies
                    }
                }
            }
            .ignoresSafeArea()
        }
        .alert("اخطار", isPresented: Binding(get: { errorText != nil },
                                             set: { if !$0 { errorText = nil } })) {
            Button("باشه", role: .cancel) { }
        } message: {
            Text(errorText ?? "")
        }
    }

    private var previewCard: some View {
        Color.clear
            .aspectRatio(1.6, contentMode: .fit)
            .overlay(photoLayer)
            .overlay(
                Image(uiImage: BackgroundPhoto.keysPreview(theme: theme,
                                                           photo: photo != nil && model.photoBackground,
                                                           keyAlpha: min(max(model.keyOpacityPercent, 40), 255)))
                    .resizable()
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var photoLayer: some View {
        if let photo = photo, model.photoBackground {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
        } else {
            Color.clear
        }
    }

    private func removePhoto() {
        BackgroundPhoto.remove()
        photo = nil
        if model.photoBackground {
            model.photoBackground = false   // saves + notifies
        } else {
            AppSettings.notifyChanged()
        }
    }
}

// MARK: - Storage / downscaling

enum BackgroundPhoto {
    /// longest side of the stored background; larger photos only waste the keyboard's memory
    static let maxSide: CGFloat = 1600
    static let previewSize = CGSize(width: 320, height: 200)

    static var url: URL { AppSettings.backgroundPhotoURL }

    static func load() -> UIImage? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    static func remove() {
        try? FileManager.default.removeItem(at: url)
    }

    /// Loads the picked image, downscales it, saves it. `completion` runs on the main queue
    /// with the saved image, or nil on failure.
    static func importImage(from provider: NSItemProvider, completion: @escaping (UIImage?) -> Void) {
        let finish: (UIImage?) -> Void = { image in
            DispatchQueue.main.async { completion(image) }
        }
        let imageType = "public.image"
        if provider.hasItemConformingToTypeIdentifier(imageType) {
            provider.loadFileRepresentation(forTypeIdentifier: imageType) { fileURL, _ in
                // the file is deleted when this block returns, so decode it right here
                if let fileURL = fileURL, let image = downscaledFile(fileURL), save(image) {
                    finish(image)
                } else {
                    loadAsObject(provider, finish)
                }
            }
        } else {
            loadAsObject(provider, finish)
        }
    }

    private static func loadAsObject(_ provider: NSItemProvider, _ finish: @escaping (UIImage?) -> Void) {
        guard provider.canLoadObject(ofClass: UIImage.self) else { finish(nil); return }
        provider.loadObject(ofClass: UIImage.self) { object, _ in
            guard let image = object as? UIImage else { finish(nil); return }
            let small = downscaled(image)
            finish(save(small) ? small : nil)
        }
    }

    /// Decodes straight to at most `maxSide` pixels (no full-size bitmap in memory), EXIF rotation applied.
    static func downscaledFile(_ fileURL: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxSide),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func downscaled(_ image: UIImage) -> UIImage {
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        let k = min(1, maxSide / max(w, h, 1))
        let size = CGSize(width: max(1, (w * k).rounded()), height: max(1, (h * k).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    @discardableResult
    static func save(_ image: UIImage) -> Bool {
        guard let data = image.jpegData(compressionQuality: 0.88) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// A few rows of keys drawn the way the keyboard draws them over a photo
    /// (or with the theme background when no photo is used).
    static func keysPreview(theme: KeyboardTheme, photo: Bool, keyAlpha: Int) -> UIImage {
        let size = previewSize
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            let d: CGFloat = 1
            if !photo { KeyPainter.drawBackground(c, theme: theme, size: size, d: d) }
            let pad: CGFloat = 6, gap: CGFloat = 5
            let rowH = (size.height - 2 * pad - 3 * gap) / 4
            let ten = [KeyKind](repeating: KeyKind.letter, count: 10)
            let nine = [KeyKind](repeating: KeyKind.letter, count: 9)
            var third = [KeyKind](repeating: KeyKind.letter, count: 7)
            third.insert(KeyKind.function, at: 0)
            third.append(KeyKind.function)
            let rows: [[KeyKind]] = [ten, nine, third]
            for (r, kinds) in rows.enumerated() {
                let n = CGFloat(kinds.count)
                let kw = (size.width - 2 * pad - (n - 1) * gap) / n
                let y = pad + CGFloat(r) * (rowH + gap)
                for (i, kind) in kinds.enumerated() {
                    let rect = CGRect(x: pad + CGFloat(i) * (kw + gap), y: y, width: kw, height: rowH)
                    drawKey(c, rect: rect, theme: theme, kind: kind, size: size, photo: photo, keyAlpha: keyAlpha)
                }
            }
            // space row: function, space, enter
            let y = pad + 3 * (rowH + gap)
            let fnW = (size.width - 2 * pad) * 0.15
            let spaceW = size.width - 2 * pad - 2 * fnW - 2 * gap
            drawKey(c, rect: CGRect(x: pad, y: y, width: fnW, height: rowH),
                    theme: theme, kind: .function, size: size, photo: photo, keyAlpha: keyAlpha)
            drawKey(c, rect: CGRect(x: pad + fnW + gap, y: y, width: spaceW, height: rowH),
                    theme: theme, kind: .letter, size: size, photo: photo, keyAlpha: keyAlpha)
            drawKey(c, rect: CGRect(x: pad + fnW + gap + spaceW + gap, y: y, width: fnW, height: rowH),
                    theme: theme, kind: .enter, size: size, photo: photo, keyAlpha: keyAlpha)
        }
    }

    private static func drawKey(_ c: CGContext, rect: CGRect, theme: KeyboardTheme, kind: KeyKind,
                                size: CGSize, photo: Bool, keyAlpha: Int) {
        let center = CGPoint(x: rect.midX / size.width, y: rect.midY / size.height)
        KeyPainter.drawKey(c, rect: rect, theme: theme, kind: kind, pressed: false,
                           center: center, photo: photo, keyAlpha: photo ? keyAlpha : 255, d: 1)
    }
}

// MARK: - PHPicker wrapper

/// System photo picker (no photo-library permission needed). Returns the picked item, or nil when cancelled.
struct PhotoPicker: UIViewControllerRepresentable {
    let onFinish: (NSItemProvider?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onFinish: (NSItemProvider?) -> Void

        init(onFinish: @escaping (NSItemProvider?) -> Void) {
            self.onFinish = onFinish
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            onFinish(results.first?.itemProvider)
        }
    }
}
