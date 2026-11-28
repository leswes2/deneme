// App/SembolView.swift
import SwiftUI
import UIKit

struct SembolView: View {

    @State private var symbols: [String] = []
    @State private var showAddAlert = false
    @State private var newSymbol = ""
    @State private var toast: String?
    @State private var toastToken = 0

    private let columns = [GridItem(.adaptive(minimum: 56), spacing: 10)]

    var body: some View {
        ScrollView {
            if symbols.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "star.square.on.square")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary)
                    Text("Sembol listesi boş")
                        .font(.headline)
                    Text("Sağ üstteki + düğmesiyle kendi sembollerini ekle.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
                .padding(.horizontal, 24)
            } else {
                Text("Dokun: kopyala. Basılı tut: sil.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.top, 12)

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(symbols, id: \.self) { symbol in
                        Button {
                            UIPasteboard.general.string = symbol
                            showToast("Kopyalandı")
                        } label: {
                            Text(symbol)
                                .font(.title2)
                                .foregroundColor(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color(.secondarySystemBackground))
                                )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                SymbolStore.remove(symbol)
                                reload()
                            } label: {
                                Label("Sil", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Semboller")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    newSymbol = ""
                    showAddAlert = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert("Sembol ekle", isPresented: $showAddAlert) {
            TextField("Örn: ★", text: $newSymbol)
            Button("Ekle") { addSymbol() }
            Button("Vazgeç", role: .cancel) {}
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

    // MARK: - İşlemler

    private func reload() {
        symbols = SymbolStore.load()
    }

    private func addSymbol() {
        if SymbolStore.add(newSymbol) {
            reload()
            showToast("Eklendi")
        } else {
            showToast("Eklenemedi (boş, aynısı var ya da kaydedilemedi)")
        }
    }

    private func showToast(_ text: String) {
        toastToken += 1
        let token = toastToken
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            if token == toastToken {
                withAnimation { toast = nil }
            }
        }
    }
}
