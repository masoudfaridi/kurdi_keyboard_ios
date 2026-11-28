import SwiftUI
import UIKit

/// Clipboard history saved by the keyboard (ClipStore): copy, delete, clear.
struct ClipboardView: View {
    @State private var items: [ClipStore.Item] = []
    @State private var confirmClear = false
    @State private var toast: String?

    var body: some View {
        List {
            Section(footer: Text("iOS فقط وقتی کیبورد باز است و «اجازه دسترسی کامل» روشن است اجازه خواندن کلیپ‌بورد را می‌دهد؛ پس متن‌هایی که کپی می‌کنید وقتی کیبورد را دوباره باز کنید اینجا ذخیره می‌شوند.")) {
                if items.isEmpty {
                    Text("هنوز متنی کپی نکرده‌اید. متن‌هایی که کپی کنید اینجا می‌آیند.")
                        .foregroundColor(.secondary)
                        .padding(.vertical, 8)
                }
                ForEach(items) { item in
                    Button {
                        copy(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text)
                                .foregroundColor(.primary)
                                .lineLimit(4)
                            Text(item.shamsiDate)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            delete(item)
                        } label: {
                            Label("حذف", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button {
                            copy(item)
                        } label: {
                            Label("کپی", systemImage: "doc.on.doc")
                        }
                        Button(role: .destructive) {
                            delete(item)
                        } label: {
                            Label("حذف", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .refreshable { reload() }
        .navigationTitle("کلیپ‌بورد")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("پاک کردن همه") { confirmClear = true }
                    .disabled(items.isEmpty)
            }
        }
        .alert("حذف همه موارد کلیپ‌بورد؟", isPresented: $confirmClear) {
            Button("پاک کردن همه", role: .destructive) { clearAll() }
            Button("لغو", role: .cancel) { }
        } message: {
            Text("همه متن‌های ذخیره‌شده پاک می‌شوند. این کار برگشت‌پذیر نیست.")
        }
        .overlay(toastView, alignment: .bottom)
        .onAppear(perform: reload)
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast = toast {
            ToastView(text: toast)
        }
    }

    private func reload() {
        items = ClipStore.list()
    }

    private func copy(_ item: ClipStore.Item) {
        UIPasteboard.general.string = item.text
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation { toast = "کپی شد" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { toast = nil }
        }
    }

    private func delete(_ item: ClipStore.Item) {
        ClipStore.delete(item)
        AppSettings.notifyChanged()
        reload()
    }

    private func clearAll() {
        ClipStore.clear()
        AppSettings.notifyChanged()
        reload()
    }
}
