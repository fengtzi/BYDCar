import XCTest
@testable import BYDCar

/// 无感判定引擎的单元测试：验证滞回、延时、边沿触发与冷却四条核心规则。
final class ProximityEngineTests: XCTestCase {

    private func makeSettings(
        unlock: Int = -62,
        lock: Int = -78,
        unlockDelay: Double = 1.0,
        lockDelay: Double = 10.0,
        cooldown: Double = 5.0
    ) -> AppSettings {
        var s = AppSettings.standard
        s.unlockRSSIThreshold = unlock
        s.lockRSSIThreshold = lock
        s.unlockDelaySeconds = unlockDelay
        s.lockDelaySeconds = lockDelay
        s.actionCooldownSeconds = cooldown
        s.autoUnlockEnabled = true
        s.autoLockEnabled = true
        return s
    }

    /// 靠近达到延时后应触发解锁。
    func testUnlockTriggersAfterDwell() {
        let engine = ProximityEngine()
        engine.apply(settings: makeSettings())

        let t0 = Date()
        XCTAssertNil(engine.handleSignal(rssi: -50, now: t0), "首次强信号不应立即解锁")
        XCTAssertNil(engine.handleSignal(rssi: -50, now: t0.addingTimeInterval(0.5)), "未到延时不应解锁")

        let event = engine.handleSignal(rssi: -50, now: t0.addingTimeInterval(1.2))
        XCTAssertEqual(event, .shouldUnlock, "持续靠近超过延时后应触发解锁")
    }

    /// 信号抖动不应在阈值附近反复触发（滞回）。
    func testHysteresisPreventsChatter() {
        let engine = ProximityEngine()
        engine.apply(settings: makeSettings(unlockDelay: 0, cooldown: 0))

        XCTAssertEqual(engine.handleSignal(rssi: -50, now: Date()), .shouldUnlock)

        // 回落到滞回区间内（-70，强于上锁阈值 -78），不应触发上锁
        XCTAssertNil(engine.handleSignal(rssi: -70, now: Date().addingTimeInterval(1)))
        XCTAssertEqual(engine.state, .near, "滞回区间内应保持靠近状态")
    }

    /// 远离需超过延时才上锁。
    func testLockRequiresDwell() {
        let engine = ProximityEngine()
        engine.apply(settings: makeSettings(unlockDelay: 0, lockDelay: 10, cooldown: 0))
        let t0 = Date()

        _ = engine.handleSignal(rssi: -50, now: t0)
        XCTAssertNil(engine.handleSignal(rssi: -95, now: t0.addingTimeInterval(2)), "远离未到延时不应上锁")
        let event = engine.handleSignal(rssi: -95, now: t0.addingTimeInterval(12.5))
        XCTAssertEqual(event, .shouldLock, "持续远离超过延时后应触发上锁")
        XCTAssertEqual(engine.state, .far)
    }

    /// 站在车旁不应重复下发解锁指令（边沿触发）。
    func testNoRepeatedUnlockWhileStillNear() {
        let engine = ProximityEngine()
        engine.apply(settings: makeSettings(unlockDelay: 0, cooldown: 0))
        let t0 = Date()

        XCTAssertEqual(engine.handleSignal(rssi: -50, now: t0), .shouldUnlock)
        XCTAssertNil(engine.handleSignal(rssi: -50, now: t0.addingTimeInterval(30)), "持续靠近不应重复解锁")
        XCTAssertNil(engine.handleSignal(rssi: -52, now: t0.addingTimeInterval(60)), "持续靠近不应重复解锁")
    }

    /// 冷却期内不重复动作。
    func testCooldownBlocksRapidActions() {
        let engine = ProximityEngine()
        engine.apply(settings: makeSettings(unlockDelay: 0, lockDelay: 0, cooldown: 30))
        let t0 = Date()

        XCTAssertEqual(engine.handleSignal(rssi: -50, now: t0), .shouldUnlock)
        // 立刻远离又靠近，冷却期内不应再次解锁
        _ = engine.handleSignal(rssi: -95, now: t0.addingTimeInterval(1))
        XCTAssertNil(engine.handleSignal(rssi: -50, now: t0.addingTimeInterval(2)), "冷却期内不应重复解锁")
    }

    /// 自动解锁关闭时不应触发解锁。
    func testAutoUnlockDisabled() {
        let engine = ProximityEngine()
        var settings = makeSettings(unlockDelay: 0)
        settings.autoUnlockEnabled = false
        engine.apply(settings: settings)

        XCTAssertNil(engine.handleSignal(rssi: -50, now: Date()), "关闭自动解锁后不应触发")
    }

    /// 自动上锁关闭时不应触发上锁。
    func testAutoLockDisabled() {
        let engine = ProximityEngine()
        var settings = makeSettings(unlockDelay: 0, lockDelay: 0, cooldown: 0)
        settings.autoLockEnabled = false
        engine.apply(settings: settings)
        let t0 = Date()

        _ = engine.handleSignal(rssi: -50, now: t0)
        XCTAssertNil(engine.handleSignal(rssi: -95, now: t0.addingTimeInterval(1)), "关闭自动上锁后不应触发")
    }

    /// 上锁阈值必须低于解锁阈值，否则配置非法。
    func testThresholdValidation() {
        var settings = AppSettings.standard
        settings.unlockRSSIThreshold = -60
        settings.lockRSSIThreshold = -50
        let validated = settings.validated()
        XCTAssertLessThan(validated.lockRSSIThreshold, validated.unlockRSSIThreshold)
    }

    /// 十六进制载荷解析。
    func testHexPayloadParsing() {
        XCTAssertEqual(CommandDispatcher.hexToBytes("A1"), [0xA1])
        XCTAssertEqual(CommandDispatcher.hexToBytes("a1 b2"), [0xA1, 0xB2])
        XCTAssertTrue(CommandDispatcher.hexToBytes("A").isEmpty, "奇数长度应解析失败")
        XCTAssertTrue(CommandDispatcher.hexToBytes("ZZ").isEmpty, "非法字符应解析失败")
    }
}
