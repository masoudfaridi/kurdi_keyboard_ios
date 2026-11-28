import SwiftUI
import UIKit

/// Port of ReadySentencesActivity: search by title, create, edit and delete ready sentences
/// (title + value). They are shown in the keyboard's ready-sentences panel.
struct ReadySentencesView: View {
    @State private var items: [ReadySentenceStore.Item] = []
    @State private var query = ""
    @State private var editor: ReadyEditorTarget?
    @State private var pendingDelete: ReadySentenceStore.Item?
    @State private var toast: String?

    private var shown: [ReadySentenceStore.Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        List {
            if items.isEmpty {
                Text("هنوز جمله آماده‌ای ندارید. با دکمه + بسازید؛ مثلاً عنوان «بانک ملی» و مقدار شماره کارت.")
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            } else if shown.isEmpty {
                Text("جمله‌ای با این عنوان پیدا نشد.")
                    .foregroundColor(.secondary)
            }
            ForEach(shown) { item in
                Button {
                    editor = .edit(item)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.headline)
                            .foregroundColor(.primary)
                        Text(item.value)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(3)
                    }
                    .padding(.vertical, 2)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        pendingDelete = item
                    } label: {
                        Label("حذف", systemImage: "trash")
                    }
                    Button {
                        editor = .edit(item)
                    } label: {
                        Label("ویرایش", systemImage: "pencil")
                    }
                    .tint(.blue)
                }
                .contextMenu {
                    Button {
                        UIPasteboard.general.string = item.value
                        showToast("کپی شد")
                    } label: {
                        Label("کپی مقدار", systemImage: "doc.on.doc")
                    }
                    Button {
                        editor = .edit(item)
                    } label: {
                        Label("ویرایش", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        pendingDelete = item
                    } label: {
                        Label("حذف", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .searchable(text: $query, prompt: "جستجوی عنوان")
        .navigationTitle("جمله‌های آماده")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    editor = .new
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("جمله آماده جدید"))
            }
        }
        .sheet(item: $editor, onDismiss: reload) { target in
            ReadySentenceEditor(target: target)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "fa_IR"))
        }
        .alert("حذف", isPresented: Binding(get: { pendingDelete != nil },
                                           set: { if !$0 { pendingDelete = nil } }),
               presenting: pendingDelete) { item in
            Button("حذف", role: .destructive) { delete(item) }
            Button("لغو", role: .cancel) { }
        } message: { item in
            Text("«\(item.title)» حذف شود؟")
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
        items = ReadySentenceStore.list()
    }

    private func delete(_ item: ReadySentenceStore.Item) {
        ReadySentenceStore.delete(item)
        AppSettings.notifyChanged()
        reload()
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { toast = nil }
        }
    }
}

enum ReadyEditorTarget: Identifiable {
    case new
    case edit(ReadySentenceStore.Item)

    var id: String {
        switch self {
        case .new: return "__new__"
        case .edit(let item): return item.id
        }
    }
}

/// Create / edit one ready sentence.
struct ReadySentenceEditor: View {
    let target: ReadyEditorTarget

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var value: String
    @State private var message: String?

    init(target: ReadyEditorTarget) {
        self.target = target
        switch target {
        case .new:
            _title = State(initialValue: "")
            _value = State(initialValue: "")
        case .edit(let item):
            _title = State(initialValue: item.title)
            _value = State(initialValue: item.value)
        }
    }

    private var editingItem: ReadySentenceStore.Item? {
        if case .edit(let item) = target { return item }
        return nil
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("عنوان")) {
                    TextField("عنوان (مثلاً: بانک ملی)", text: $title)
                }
                Section(header: Text("مقدار"), footer: Text("متنی که با یک لمس تایپ می‌شود")) {
                    TextEditor(text: $value)
                        .frame(minHeight: 140)
                }
            }
            .navigationTitle(editingItem == nil ? "جمله آماده جدید" : "ویرایش")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("لغو") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("ذخیره") { save() }
                }
            }
            .alert("اخطار", isPresented: Binding(get: { message != nil },
                                                 set: { if !$0 { message = nil } })) {
                Button("باشه", role: .cancel) { }
            } message: {
                Text(message ?? "")
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            message = "عنوان و مقدار را بنویسید."
            return
        }
        let sameTitle = editingItem?.title == t
        if !sameTitle && ReadySentenceStore.exists(title: t) {
            message = "جمله‌ای با این عنوان وجود دارد."
            return
        }
        guard ReadySentenceStore.save(title: t, value: value, replacing: editingItem?.file) else {
            message = "ذخیره نشد. عنوان کوتاه‌تری بنویسید."
            return
        }
        AppSettings.notifyChanged()
        dismiss()
    }
}
