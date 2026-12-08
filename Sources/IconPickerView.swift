import SwiftUI
import UIKit

struct IconPickerView: View {
    @StateObject private var manager = IconManager()

    var body: some View {
        List {
            Section {
                ForEach(AppIconOption.allCases) { option in
                    Button {
                        Task { await manager.select(option) }
                    } label: {
                        HStack(spacing: 14) {
                            preview(for: option)
                            Text(option.title)
                                .foregroundStyle(.primary)
                            Spacer()
                            if manager.current == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if let message = manager.errorMessage {
                Section {
                    Text(message)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Uygulama Simgesi")
        .onAppear { manager.refresh() }
    }

    @ViewBuilder
    private func preview(for option: AppIconOption) -> some View {
        if let name = option.previewName, let image = UIImage(named: name) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        } else {
            Image(systemName: "app.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .foregroundStyle(.secondary)
        }
    }
}
