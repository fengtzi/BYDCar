import Foundation

/// 无感解锁的工作模式。
enum ProximityMode: String, CaseIterable, Codable, Identifiable {
    /// 手机扫描车端/钥匙信标，靠近解锁、远离上锁（最通用）。
    case scanBeacon
    /// 手机作为蓝牙外设广播身份，由车端识别（"手机即钥匙"）。
    case advertiseBeacon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scanBeacon: return "扫描信标"
        case .advertiseBeacon: return "手机即钥匙"
        }
    }

    var detail: String {
        switch self {
        case .scanBeacon:
            return "手机持续扫描车载蓝牙信标，信号强度进入阈值判定为靠近。"
        case .advertiseBeacon:
            return "手机作为蓝牙外设广播身份特征，由车端模块识别并执行动作。"
        }
    }
}

/// 下发通道。
enum DispatchChannel: String, CaseIterable, Codable, Identifiable {
    /// 蓝牙 GATT 写入（车端模块/继电器）。
    case bluetooth
    /// HTTP 调用自建网关 / 车机接口。
    case http
    /// 仅本地记录，不真正下发（演示用）。
    case mock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bluetooth: return "蓝牙写入"
        case .http: return "HTTP 网关"
        case .mock: return "演示模式"
        }
    }
}

/// 用户可配置项。持久化到 UserDefaults（不含密钥，密钥走 Keychain）。
struct AppSettings: Codable, Equatable {
    // —— 信标识别 ——
    /// 目标信标的 Service UUID（扫描模式）。
    var beaconServiceUUID: String = ""
    /// 目标信标的广播名过滤（留空表示不过滤）。
    var beaconNameFilter: String = ""
    /// 手机广播身份时使用的 Service UUID。
    var advertisedServiceUUID: String = "FFF0"
    /// 手机广播身份时使用的名字前缀。
    var advertisedNamePrefix: String = "BYDKey"

    // —— 距离判定 ——
    /// 进入"靠近"的 RSSI 阈值（dBm，越大越近）。
    var unlockRSSIThreshold: Int = -62
    /// 退出"远离"的 RSSI 阈值，需要比 unlock 低（滞回）。
    var lockRSSIThreshold: Int = -78
    /// 靠近持续多少秒后执行解锁。
    var unlockDelaySeconds: Double = 1.5
    /// 远离持续多少秒后执行上锁。
    var lockDelaySeconds: Double = 15.0
    /// 两次动作之间的最小间隔，避免频繁触发。
    var actionCooldownSeconds: Double = 8.0

    // —— 行为开关 ——
    var proximityMode: ProximityMode = .scanBeacon
    var dispatchChannel: DispatchChannel = .mock
    var autoUnlockEnabled: Bool = true
    var autoLockEnabled: Bool = true
    /// 熄火后仍允许自动上锁（默认允许）。
    var lockWhenParkedOnly: Bool = true

    // —— 指令通道 ——
    /// 蓝牙写入的目标 Characteristic UUID。
    var writeCharacteristicUUID: String = ""
    /// 蓝牙写入的载荷（十六进制字符串，如 unlock=A1，lock=A2）。
    var unlockPayloadHex: String = "A1"
    var lockPayloadHex: String = "A2"

    // —— HTTP 网关 ——
    var gatewayBaseURL: String = "http://192.168.1.10:8080"
    var gatewayUnlockPath: String = "/api/vehicle/unlock"
    var gatewayLockPath: String = "/api/vehicle/lock"
    var gatewayToken: String = ""

    // —— 其它 ——
    var hapticsEnabled: Bool = true
    var demoMode: Bool = true

    /// 默认配置。
    static let standard = AppSettings()

    /// 校验阈值合法性：上锁阈值必须低于解锁阈值，否则会反复抖动。
    func validated() -> AppSettings {
        var copy = self
        if copy.lockRSSIThreshold >= copy.unlockRSSIThreshold {
            copy.lockRSSIThreshold = copy.unlockRSSIThreshold - 12
        }
        copy.unlockDelaySeconds = max(0, copy.unlockDelaySeconds)
        copy.lockDelaySeconds = max(0, copy.lockDelaySeconds)
        copy.actionCooldownSeconds = max(0, copy.actionCooldownSeconds)
        return copy
    }
}
