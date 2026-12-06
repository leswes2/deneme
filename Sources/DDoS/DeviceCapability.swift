import Foundation
import UIKit

enum DeviceCapability {
    static var modelIdentifier: String {
        var sysinfo = utsname()
        uname(&sysinfo)
        let mirror = Mirror(reflecting: sysinfo.machine)
        return mirror.children.reduce(into: "") { acc, el in
            if let v = el.value as? Int8, v != 0 {
                acc.append(Character(UnicodeScalar(UInt8(v))))
            }
        }
    }

    static var isiPhone11Family: Bool {
        ["iPhone12,1", "iPhone12,3", "iPhone12,5"].contains(modelIdentifier)
    }

    static var physicalRAMGB: Double {
        Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
    }

    static var cpuCores: Int { ProcessInfo.processInfo.processorCount }

    /// iPhone 11 (4GB) → 180 socket. NWConnection için güvenli üst sınır.
    static var maxNWSockets: Int {
        let ram = physicalRAMGB
        if ram >= 8 { return 280 }
        if ram >= 6 { return 220 }
        if ram >= 4 { return 180 }
        if ram >= 3 { return 120 }
        return 80
    }

    /// URLSession task sayısı (kuyruğa girer, gerçek aktif 6/host).
    static var maxURLSessionTasks: Int { maxNWSockets * 2 }

    /// Dispatcher Task.detached sayısı.
    static var maxDispatchers: Int {
        max(32, min(256, cpuCores * 32))
    }

    static var summary: String {
        "\(modelIdentifier) · \(String(format: "%.1f", physicalRAMGB))GB · \(cpuCores) çekirdek"
    }
}
