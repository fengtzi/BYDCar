import Foundation

/// 距离判定状态。
enum ProximityState: String, Equatable {
    /// 未获得任何信号。
    case unknown
    /// 靠近（达到解锁阈值）。
    case near
    /// 远离。
    case far

    var displayName: String {
        switch self {
        case .unknown: return "未检测"
        case .near: return "接近中"
        case .far: return "远离"
        }
    }
}

/// 无感解锁事件。
enum ProximityEvent: Equatable {
    /// 应执行解锁。
    case shouldUnlock
    /// 应执行上锁。
    case shouldLock
}

/// 无感解锁判定引擎。
///
/// 设计要点：
/// 1. **滞回（hysteresis）**：进入用 `unlockRSSIThreshold`，退出用更低的 `lockRSSIThreshold`，
///    避免信号在阈值附近抖动导致反复开关门。
/// 2. **延时确认（dwell time）**：靠近需持续 N 秒才解锁，远离需持续 N 秒才上锁，
///    防止路过 / 短暂信号波动误触发。
/// 3. **边沿触发（edge trigger）**：解锁只在"进入靠近区"这一rising edge 上触发一次，
///    长时间站在车旁不会重复下发解锁指令。
/// 4. **冷却（cooldown）**：两次动作之间的最小间隔，避免命令风暴。
/// 5. **信号老化（staleness）**：后台扫描回调不可靠，超过阈值无新信号时保持现状，
///    不触发上锁（防止 App 被挂起后误锁车）。
final class ProximityEngine {
    private(set) var state: ProximityState = .unknown

    private var settings = AppSettings.standard
    /// 当前是否处于"靠近区"（用于边沿触发）。
    private var inNearZone = false
    /// 本次靠近周期内是否已触发过解锁。
    private var unlockFiredInZone = false
    /// 进入靠近区的时间。
    private var nearSince: Date?
    /// 进入远离区的时间。
    private var farSince: Date?
    /// 上次动作时间，用于冷却。
    private var lastActionAt: Date?
    /// 最近一次信号强度。
    private var lastRSSI: Int = -127

    func apply(settings: AppSettings) {
        self.settings = settings.validated()
    }

    func reset() {
        state = .unknown
        inNearZone = false
        unlockFiredInZone = false
        nearSince = nil
        farSince = nil
        lastActionAt = nil
        lastRSSI = -127
    }

    /// 供 UI 显示的最近信号强度。
    var currentRSSI: Int { lastRSSI }

    /// 距上次动作的时间间隔。
    func timeSinceLastAction(now: Date = Date()) -> TimeInterval? {
        guard let lastActionAt else { return nil }
        return now.timeIntervalSince(lastActionAt)
    }

    /// 处理一次 RSSI 采样。
    /// - Parameters:
    ///   - rssi: 信号强度（dBm），数值越大距离越近。
    ///   - now: 采样时间。
    ///   - force: true 时忽略冷却（用于 App 内手动触发）。
    /// - Returns: 本次采样触发的动作事件，无动作返回 nil。
    func handleSignal(rssi: Int, now: Date = Date(), force: Bool = false) -> ProximityEvent? {
        lastRSSI = rssi

        let unlockThreshold = settings.unlockRSSIThreshold
        let lockThreshold = settings.lockRSSIThreshold

        // —— 强信号区：靠近 ——
        if rssi >= unlockThreshold {
            if !inNearZone {
                // rising edge：刚进入靠近区，重置计时与触发标记。
                inNearZone = true
                unlockFiredInZone = false
                nearSince = now
                farSince = nil
                state = .near
            }
            let dwell = now.timeIntervalSince(nearSince ?? now)
            if !unlockFiredInZone,
               settings.autoUnlockEnabled,
               dwell >= settings.unlockDelaySeconds,
               canAct(now: now, force: force) {
                unlockFiredInZone = true
                lastActionAt = now
                return .shouldUnlock
            }
            return nil
        }

        // —— 弱信号区：远离 ——
        if rssi <= lockThreshold {
            if inNearZone {
                if farSince == nil { farSince = now }
                let dwell = now.timeIntervalSince(farSince ?? now)
                if dwell >= settings.lockDelaySeconds {
                    inNearZone = false
                    unlockFiredInZone = false
                    nearSince = nil
                    farSince = nil
                    state = .far
                    if settings.autoLockEnabled && canAct(now: now, force: force) {
                        lastActionAt = now
                        return .shouldLock
                    }
                }
            } else if state == .unknown {
                state = .far
            }
            return nil
        }

        // —— 中间地带：维持当前状态并清除两侧计时器 ——
        nearSince = nil
        farSince = nil
        return nil
    }

    /// 心跳：信号老化检查。
    ///
    /// 故意不改变状态：App 在后台被系统挂起后若直接判定为"远离"，
    /// 会造成车辆在用户仍在附近时被误上锁。
    func tick(now: Date = Date()) -> ProximityEvent? {
        nil
    }

    private func canAct(now: Date, force: Bool) -> Bool {
        if force { return true }
        guard let lastActionAt else { return true }
        return now.timeIntervalSince(lastActionAt) >= settings.actionCooldownSeconds
    }
}
