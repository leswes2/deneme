// CallDirectory/CallDirectoryHandler.swift
import Foundation
import CallKit

final class CallDirectoryHandler: CXCallDirectoryProvider {

    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self

        // Her seferinde listeyi baştan yükle: artımlı mod karmaşası olmasın.
        if context.isIncremental {
            context.removeAllBlockingEntries()
        }

        // "+905xxxxxxxxx" -> 905xxxxxxxxx (Int64). Tekrarları at, artan sırada ver.
        var numaralar = Set<Int64>()
        for n in EngelAyar.engelliListe {
            let rakamlar = n.replacingOccurrences(of: "+", with: "")
            if let deger = Int64(rakamlar) {
                numaralar.insert(deger)
            }
        }

        for deger in numaralar.sorted() {
            context.addBlockingEntry(withNextSequentialPhoneNumber: deger)
        }

        context.completeRequest()
    }
}

extension CallDirectoryHandler: CXCallDirectoryExtensionContextDelegate {
    func requestFailed(for extensionContext: CXCallDirectoryExtensionContext,
                       withError error: Error) {
        // Uzantı paylaşılan alana yazamaz; hata sessizce geçilir.
    }
}
