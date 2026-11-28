// App/NotlarView.swift
import SwiftUI

struct NotlarView: View {
    @State private var notlar: [NoteItem] = []
    @State private var duzenleme: NotDuzenleme?
    @State private var kayitHatasi = false

    var body: some View {
        List {
            if AppGroup.containerURL == nil {
                Section {
                    Text("Ortak klasör bulunamadı. Notlar kaydedilemez. Durum sekmesinden testi kontrol et.")
                        .font(.callout)
                        .foregroundColor(.red)
                }
            }

            if kayitHatasi {
                Section {
                    Text("Son kayıt başarısız oldu.")
                        .font(.callout)
                        .foregroundColor(.red)
                }
            }

            if notlar.isEmpty {
                Section {
                    Text("Henüz not yok. Sağ üstteki + ile ekle.")
                        .foregroundColor(.secondary)
                }
            } else {
                Section {
                    ForEach(notlar) { not in
                        Button {
                            duzenleme = NotDuzenleme(noteID: not.id, metin: not.text)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(not.text)
                                    .lineLimit(3)
                                    .foregroundColor(.primary)
                                Text(not.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        let silinecekler = offsets.map { notlar[$0].id }
                        var hepsiTamam = true
                        for id in silinecekler {
                            if !NotesStore.delete(id: id) { hepsiTamam = false }
                        }
                        kayitHatasi = !hepsiTamam
                        yukle()
                    }
                }
            }
        }
        .navigationTitle("Not defteri")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    duzenleme = NotDuzenleme(noteID: nil, metin: "")
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $duzenleme) { secili in
            NotDuzenleView(baslangic: secili.metin) { yeniMetin in
                kaydet(secili: secili, metin: yeniMetin)
            }
        }
        .onAppear { yukle() }
    }

    private func yukle() {
        notlar = NotesStore.load()
    }

    private func kaydet(secili: NotDuzenleme, metin: String) {
        let temiz = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !temiz.isEmpty else { return }

        let basarili: Bool
        if let id = secili.noteID {
            basarili = NotesStore.update(id: id, text: temiz)
        } else {
            basarili = NotesStore.add(temiz)
        }
        kayitHatasi = !basarili
        yukle()
    }
}

// MARK: - Düzenleme verisi

private struct NotDuzenleme: Identifiable {
    let id = UUID()
    let noteID: UUID?
    let metin: String
}

// MARK: - Düzenleme ekranı

private struct NotDuzenleView: View {
    let baslangic: String
    let onKaydet: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var metin: String
    @FocusState private var odakta: Bool

    init(baslangic: String, onKaydet: @escaping (String) -> Void) {
        self.baslangic = baslangic
        self.onKaydet = onKaydet
        _metin = State(initialValue: baslangic)
    }

    private var bosMu: Bool {
        metin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $metin)
                .focused($odakta)
                .padding(.horizontal, 12)
                .navigationTitle("Not")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Vazgeç") { dismiss() }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Kaydet") {
                            onKaydet(metin)
                            dismiss()
                        }
                        .disabled(bosMu)
                    }
                }
                .onAppear { odakta = true }
        }
    }
}
