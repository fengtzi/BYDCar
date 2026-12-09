import Foundation
import Combine
import SwiftUI
import CoreBluetooth
import UIKit

/// 全局 App 状态：串联蓝牙、判定引擎、指令下发与车辆状态。
///
/// 全类标记 `@MainActor`：
/// - 所有 `@Published` 状态只在主线程更新，符合 SwiftUI 要求；
/// - Combine 的 `sink` 闭包是非 `@Sendable` 的，会继承所在上下文的 actor 隔离，
///   因此在闭包内直接访问 `self` 的隔离成员是安全的。
@MainActor
final class AppState: ObservableObject {
    let ble: BLEManager
    let dispatcher: CommandDispatcher
    let engine = ProximityEngine()
    let log = LogCenter()

    @Published var settings: AppSettings {
        didSet { persistSettings() }
    }
    @Published var vehicle = VehicleState()

    // —— 蓝牙镜像状态（供 UI 观察） ——
    @Published private(set) var bluetoothState: BLEManager.State = .unknown
    @Published private(set) var isScanning = false
    @Published private(set) var isAdvertising = false
    @Published private(set) var strongestRSSI: Int = -127
    @Published private(set) var nearestBeaconName: String = ""
    @Published private(set) var discoveredBeacons: [BeaconSignal] = []

    @Published private(set) var proximityState: ProximityState = .unknown
    @Published private(set) var isAutoProximityRunning = false
    @Published var showingSettings = false
    @Published var showingLogs = false
    @Published var lastAutoAction: String = ""
    @Published var toast: String = ""

    private var cancellables = Set<AnyCancellable>()
    private var tickTimer: Timer?
    private var demoTimer: Timer?
    /// 防止 didSet 中回写 settings 造成递归。
    private var isNormalizingSettings = false

    init() {
        let loaded = SettingsStore.load()
        self.settings = loaded
        self.ble = BLEManager()
        self.dispatcher = CommandDispatcher(ble: ble)

        ble.apply(settings: loaded)
        dispatcher.apply(settings: loaded)
        engine.apply(settings: loaded)

        bind()
        startDemoLoop()
    }

    // MARK: - 绑定

    private func bind() {
        ble.$state
            .sink { [weak self] state in
                self?.handleBluetoothState(state)
            }
            .store(in: &cancellables)

        ble.$strongestRSSI
            .dropFirst()
            .sink { [weak self] rssi in
                self?.handleSignal(rssi)
            }
            .store(in: &cancellables)

        ble.$nearestBeaconName
            .sink { [weak self] name in
                self?.nearestBeaconName = name
            }
            .store(in: &cancellables)

        ble.$isScanning
            .sink { [weak self] value in
                self?.isScanning = value
            }
            .store(in: &cancellables)

        ble.$isAdvertising
            .sink { [weak self] value in
                self?.isAdvertising = value
            }
            .store(in: &cancellables)

        ble.$beacons
            .sink { [weak self] beacons in
                self?.discoveredBeacons = beacons
            }
            .store(in: &cancellables)

        ble.$lastError
            .compactMap { $0 }
            .sink { [weak self] message in
                self?.log.log(message, level: .warning)
            }
            .store(in: &cancellables)

        ble.$lastWriteStatus
            .compactMap { $0 }
            .sink { [weak self] status in
                guard let self else { return }
                self.log.log(status, level: status.hasPrefix("写入完成") ? .success : .error)
            }
            .store(in: &cancellables)
    }

    private func handleBluetoothState(_ state: BLEManager.State) {
        bluetoothState = state
        if state.isUsable {
            log.log("蓝牙状态：\(state.displayName)", level: .success)
            applyProximityMode()
        } else {
            isAutoProximityRunning = false
            if state != .unknown && state != .resetting {
                log.log("蓝牙不可用：\(state.displayName)", level: .error)
            }
        }
    }

    /// 校验并持久化配置。
    ///
    /// 阈值非法时（例如上锁阈值 ≥ 解锁阈值）自动修正，
    /// 通过 `isNormalizingSettings` 防止 didSet 递归。
    private func persistSettings() {
        guard !isNormalizingSettings else { return }

        let validated = settings.validated()
        if validated != settings {
            isNormalizingSettings = true
            settings = validated
            isNormalizingSettings = false
        }

        SettingsStore.save(settings)
        ble.apply(settings: settings)
        dispatcher.apply(settings: settings)
        engine.apply(settings: settings)
    }

    // MARK: - 无感流程

    /// 按当前模式启动/停止无感监听。
    func applyProximityMode() {
        switch settings.proximityMode {
        case .scanBeacon:
            ble.stopAdvertising()
            ble.startScanning()
            isAutoProximityRunning = ble.isScanning
            log.log("已启动信标扫描，等待靠近判定", level: .info)
        case .advertiseBeacon:
            ble.stopScanning()
            ble.startAdvertising()
            isAutoProximityRunning = ble.isAdvertising
            log.log("已开启手机蓝牙广播，等待车端识别", level: .info)
        }
        startTick()
    }

    func toggleAutoProximity() {
        if isAutoProximityRunning {
            ble.stopScanning()
            ble.stopAdvertising()
            isAutoProximityRunning = false
            tickTimer?.invalidate()
            tickTimer = nil
            log.log("已暂停无感监听", level: .info)
        } else {
            applyProximityMode()
        }
    }

    private func startTick() {
        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                _ = self.engine.tick()
                self.proximityState = self.engine.state
            }
        }
    }

    private func handleSignal(_ rssi: Int) {
        guard isAutoProximityRunning else { return }
        let event = engine.handleSignal(rssi: rssi)
        if proximityState != engine.state {
            proximityState = engine.state
        }
        switch event {
        case .shouldUnlock:
            vehicle.isLocked = false
            lastAutoAction = "已自动解锁"
            log.log("距离判定：靠近 → 执行解锁", level: .success)
            Haptics.success(settings.hapticsEnabled)
            Task { await execute(.unlock, auto: true) }
        case .shouldLock:
            if settings.lockWhenParkedOnly && vehicle.isMoving {
                log.log("距离判定：远离，但车辆仍在行驶，跳过上锁", level: .warning)
                return
            }
            vehicle.isLocked = true
            lastAutoAction = "已自动上锁"
            log.log("距离判定：远离 → 执行上锁", level: .success)
            Haptics.success(settings.hapticsEnabled)
            Task { await execute(.lock, auto: true) }
        case nil:
            break
        }
    }

    // MARK: - 指令

    /// 执行一条车辆指令。
    func execute(_ command: VehicleCommand, auto: Bool = false) async {
        if !auto && command == .unlock { vehicle.isLocked = false }
        if !auto && command == .lock { vehicle.isLocked = true }
        let result = await dispatcher.dispatch(command)
        switch result {
        case .success(let message):
            log.log("\(auto ? "[无感] " : "")\(message)", level: .success)
        case .failure(let message):
            log.log("\(auto ? "[无感] " : "")\(message)", level: .error)
            if auto { Haptics.error(settings.hapticsEnabled) }
        case .skipped(let message):
            log.log(message, level: .warning)
        }
    }

    /// 手动解锁 / 上锁。
    func toggleLock() {
        Haptics.impact(settings.hapticsEnabled)
        let command: VehicleCommand = vehicle.isLocked ? .unlock : .lock
        Task { await execute(command) }
    }

    // MARK: - 演示数据

    /// 演示模式下循环刷新车辆状态，让 UI 有真实的动态效果。
    private func startDemoLoop() {
        demoTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.settings.demoMode else { return }
                self.vehicle.batteryPercent = max(5, min(100, self.vehicle.batteryPercent + (self.vehicle.charging ? 1 : -0.2)))
                if self.vehicle.charging {
                    self.vehicle.chargingSoc = self.vehicle.batteryPercent
                }
                self.vehicle.rangeKm = Int(self.vehicle.batteryPercent * 5.2)
                self.vehicle.cabinTemp = max(18, min(30, self.vehicle.cabinTemp + (self.vehicle.acOn ? -0.1 : 0.05)))
                self.vehicle.updatedAt = Date()
            }
        }
    }
}

/// 触觉反馈封装。
enum Haptics {
    static func impact(_ enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success(_ enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error(_ enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
