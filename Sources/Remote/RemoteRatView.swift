// Sources/Remote/RemoteRatView.swift
import SwiftUI

struct RemoteRatView: View {
    @StateObject private var rat = RatCore()
    @State private var deviceId: String = ""
    @State private var command: String = "shell"
    @State private var args: String = "id"
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Connection Bar
                HStack {
                    TextField("Android ID", text: $deviceId)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    
                    Button(rat.isConnected ? "Disconnect" : "Connect") {
                        if rat.isConnected {
                            rat.disconnect()
                        } else {
                            rat.connect(deviceId: deviceId)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(rat.isConnected ? .red : .green)
                }
                .padding()
                
                // Console Logs
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(rat.logs) { log in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(log.time, style: .time)
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text(log.text)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(log.isOutgoing ? .green : .primary)
                                }
                                .id(log.id)
                            }
                        }
                        .padding()
                    }
                    .background(Color(.secondarySystemBackground))
                    .onChange(of: rat.logs.count) { _, _ in
                        if let last = rat.logs.last {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }
                
                // Command Input
                HStack {
                    Picker("", selection: $command) {
                        Text("shell").tag("shell")
                        Text("info").tag("info")
                    }
                    .pickerStyle(.menu)
                    
                    TextField("Arguments", text: $args)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    
                    Button {
                        rat.sendCommand(action: command, args: args)
                    } label: {
                        Image(systemName: "paperplane.fill")
                    }
                    .disabled(!rat.isConnected)
                }
                .padding()
            }
            .navigationTitle("Remote Console")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
