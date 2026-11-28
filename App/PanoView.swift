// App/PanoView.swift
import SwiftUI
import UIKit

struct ClipEditorState: Identifiable {
    let id = UUID()
    var itemID: UUID?
    var text: String
}

struct PanoView: View {

    @State private var items: [ClipItem] = []
    @State private var showClearConfirm = false
    @State private var toast: String?
    @State private var toastToken = 0
    @State private var editor: ClipEditorState?

    private var pinnedItems: [ClipItem] { items.filter { $0.isPinned } }
    private var unpinnedItems: [ClipItem] { items.filter { !$0.isPinned } }

    var body: some View {
        List {
            if items.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 36))
                            .foregroundColor(.secondary)
                        Text("Pano geçmişi boş")
                            .font(.headline)
                        Text("Klavye çalışınca kopyaladıkların burada görünür. Sağ üstteki menüden elle yazıp ekleyebilir veya panodaki metni ekleyebilirsin.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            }

            if !pinnedItems.isEmpty {
                Section("Sabitlenenler") {
                    ForEach(pinnedItems) { item in
                        row(for: item)
                    }
                }
            }

            if !unpinnedItems.isEmpty {
                Section("Son kopyalananlar") {
                    ForEach(unpinnedItems) { item in
                        row(for: item)
                    }
                }
            }
        }
        .navigationTitle("Pano Geçmişi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        editor = ClipEditorState(itemID: nil, text: "")
                    } label: {
                        Label("Elle yaz ve ekle", systemImage: "square.and.pencil")
                    }
                    Button {
                        addFromPasteboard()
                    } label: {
                        Label("Panodan ekle", systemImage: "plus.square.on.square")
                    }
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("Sabit olmayanları temizle", systemImage: "trash")
                    }
                    .disabled(unpinnedItems.isEmpty)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog(
            "Sabitlenmemiş tüm kayıtlar silinsin mi?",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("Temizle", role: .destructive) {
                ClipboardStore.clearUnpinned()
                reload()
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .sheet(item: $editor) { state in
            ClipEditorView(
                title: state.itemID == nil ? "Yeni kayıt" : "Kaydı düzenle",
                initialText: state.text
            ) { newText in
                saveEditor(state, newText)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = toast {
                Text(toast)
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .foregroundColor(.white)
                    .padding(.bottom, 24)
                    .transition(.opacity)
            }
        }
        .onAppear { reload() }
    }

    // MARK: - Satır

    @ViewBuilder
    private func row(for item: ClipItem) -> some View {
        Button {
            UIPasteboard.general.string = item.text
            showToast("Kopyalandı")
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                            .padding(.top, 2)
                    }
                    Text(item.text)
                        .font(.body)
                        .foregroundColor(.primary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                Text(item.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                ClipboardStore.delete(id: item.id)
                reload()
            } label: {
                Label("Sil", systemImage: "trash")
            }
            Button {
                editor = ClipEditorState(itemID: item.id, text: item.text)
            } label: {
                Label("Düzenle", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                ClipboardStore.togglePin(id: item.id)
                reload()
            } label: {
                Label(item.isPinned ? "Sabiti kaldır" : "Sabitle",
                      systemImage: item.isPinned ? "pin.slash" : "pin")
            }
            .tint(.orange)
        }
    }

    // MARK: - İşlemler

    private func reload() {
        items = ClipboardStore.load()
    }

    private func addFromPasteboard() {
        guard let text = UIPasteboard.general.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Panoda metin yok")
            return
        }
        if ClipboardStore.add(text) {
            reload()
            showToast("Eklendi")
        } else {
            showToast("Kaydedilemedi")
        }
    }

    private func saveEditor(_ state: ClipEditorState, _ newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("Boş olamaz")
            return
        }
        if let itemID = state.itemID {
            var all = ClipboardStore.load()
            guard let index = all.firstIndex(where: { $0.id == itemID }) else {
                showToast("Kayıt bulunamadı")
                return
            }
            all[index].text = trimmed
            if ClipboardStore.save(all) {
                reload()
                showToast("Güncellendi")
            } else {
                showToast("Kaydedilemedi")
            }
        } else {
            if ClipboardStore.add(trimmed) {
                reload()
                showToast("Eklendi")
            } else {
                showToast("Kaydedilemedi")
            }
        }
    }

    private func showToast(_ text: String) {
        toastToken += 1
        let token = toastToken
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if token == toastToken {
                withAnimation { toast = nil }
            }
        }
    }
}

// MARK: - Yazma ekranı

private struct ClipEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State private var text: String
    let onSave: (String) -> Void

    init(title: String, initialText: String, onSave: @escaping (String) -> Void) {
        self.title = title
        _text = State(initialValue: initialText)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding(12)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Kaydet") {
                            onSave(text)
                            dismiss()
                        }
                    }
                }
        }
    }
}
