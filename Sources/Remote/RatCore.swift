// Sources/Remote/RatCore.swift
import Foundation
import Combine
import CocoaMQTT
import CommonCrypto

struct RatLog: Identifiable {
    let id = UUID()
    let time = Date()
    let text: String
    let isOutgoing: Bool
}

class RatCore: NSObject, ObservableObject, CocoaMQTTDelegate {
    @Published var isConnected = false
    @Published var logs: [RatLog] = []

    private var mqtt: CocoaMQTT?
    private let broker = "broker.emqx.io"
    private let aesKey = "0123456789abcdef0123456789abcdef"

    private var topicCmd: String = ""
    private var topicRes: String = ""
    private var currentDeviceId: String = ""

    func connect(deviceId: String) {
        currentDeviceId = deviceId
        topicCmd = "darktools/\(deviceId)/cmd"
        topicRes = "darktools/\(deviceId)/res"

        if let existing = mqtt {
            existing.delegate = nil
            existing.disconnect()
            mqtt = nil
        }

        let clientID = "ios_\(deviceId)_\(UUID().uuidString.prefix(6))"
        let client = CocoaMQTT(clientID: clientID, host: broker, port: 1883)
        client.delegate = self
        client.keepAlive = 10
        client.cleanSession = false
        client.autoReconnect = true
        client.autoReconnectTimeInterval = 2
        client.username = nil
        client.password = nil
        mqtt = client
        client.connect()
    }

    func disconnect() {
        mqtt?.autoReconnect = false
        mqtt?.disconnect()
        isConnected = false
    }

    func sendCommand(action: String, args: String) {
        guard let mqtt = mqtt, mqtt.connState == .connected else {
            appendLog("Not connected.", outgoing: false)
            return
        }
        let rawCmd = "\(action):\(args)"
        let encrypted = encryptECB(rawCmd)
        if encrypted.isEmpty { return }

        mqtt.publish(topicCmd, withString: encrypted, qos: .qos1)
        appendLog("-> \(rawCmd)", outgoing: true)
    }

    private func appendLog(_ text: String, outgoing: Bool) {
        DispatchQueue.main.async {
            self.logs.append(RatLog(text: text, isOutgoing: outgoing))
        }
    }

    private func subscribeRes() {
        guard let mqtt = mqtt else { return }
        mqtt.subscribe(topicRes, qos: .qos1)
    }

    // MARK: - CocoaMQTTDelegate

    func mqtt(_ mqtt: CocoaMQTT, didConnectAck ack: CocoaMQTTConnAck) {
        if ack == .accept {
            DispatchQueue.main.async { self.isConnected = true }
            subscribeRes()
            appendLog("Connected to MQTT Broker.", outgoing: false)
        } else {
            DispatchQueue.main.async { self.isConnected = false }
            appendLog("Connect rejected: \(ack).", outgoing: false)
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didPublishMessage message: CocoaMQTTMessage, id: UInt16) {}
    func mqtt(_ mqtt: CocoaMQTT, didPublishAck id: UInt16) {}

    func mqtt(_ mqtt: CocoaMQTT, didReceiveMessage message: CocoaMQTTMessage, id: UInt16) {
        let payload = message.string ?? ""
        let decrypted = decryptECB(payload)
        if !decrypted.isEmpty {
            appendLog("<- \(decrypted)", outgoing: false)
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didSubscribeTopics success: NSDictionary, failed: [String]) {
        if !failed.isEmpty {
            appendLog("Subscribe failed: \(failed).", outgoing: false)
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didUnsubscribeTopics topics: [String]) {}
    func mqttDidPing(_ mqtt: CocoaMQTT) {}
    func mqttDidReceivePong(_ mqtt: CocoaMQTT) {}

    func mqttDidDisconnect(_ mqtt: CocoaMQTT, withError err: Error?) {
        DispatchQueue.main.async { self.isConnected = false }
        appendLog("Disconnected. \(err?.localizedDescription ?? "")", outgoing: false)
    }

    // MARK: - AES-256 ECB Crypto

    private func encryptECB(_ text: String) -> String {
        guard let data = text.data(using: .utf8),
              let keyData = aesKey.data(using: .utf8) else { return "" }

        var outLength = Int(0)
        var outData = Data(count: data.count + kCCBlockSizeAES128)

        let status = outData.withUnsafeMutableBytes { outBytes in
            data.withUnsafeBytes { dataBytes in
                keyData.withUnsafeBytes { keyBytes in
                    CCCrypt(CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, keyData.count,
                            nil,
                            dataBytes.baseAddress, data.count,
                            outBytes.baseAddress, data.count + kCCBlockSizeAES128,
                            &outLength)
                }
            }
        }

        if status == kCCSuccess {
            outData.removeSubrange(outLength..<outData.count)
            return outData.base64EncodedString()
        }
        return ""
    }

    private func decryptECB(_ base64: String) -> String {
        guard let data = Data(base64Encoded: base64),
              let keyData = aesKey.data(using: .utf8) else { return "" }

        var outLength = Int(0)
        var outData = Data(count: data.count + kCCBlockSizeAES128)

        let status = outData.withUnsafeMutableBytes { outBytes in
            data.withUnsafeBytes { dataBytes in
                keyData.withUnsafeBytes { keyBytes in
                    CCCrypt(CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, keyData.count,
                            nil,
                            dataBytes.baseAddress, data.count,
                            outBytes.baseAddress, data.count + kCCBlockSizeAES128,
                            &outLength)
                }
            }
        }

        if status == kCCSuccess {
            outData.removeSubrange(outLength..<outData.count)
            return String(data: outData, encoding: .utf8) ?? ""
        }
        return ""
    }
}
