import Foundation
import CoreBluetooth
import Combine
import UIKit

/// 扫描到的信标信息。
struct BeaconSignal: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var lastSeen: Date
    var serviceUUIDs: [String]
}

/// 蓝牙中心/外设统一管理器。
///
/// - `scanMode`：持续扫描目标信标，采集 RSSI，用于判断手机与车辆的相对距离。
/// - `advertiseMode`：手机作为外设广播身份标识，供车端识别（"手机即钥匙"）。
///
/// 说明：后台扫描依赖 `UIBackgroundModes` 中的 `bluetooth-central`，
/// 且 iOS 会在后台对扫描结果做合并回调，因此 RSSI 采样间隔不保证实时，
/// 距离判定需要容忍较大的时间间隔。
///
/// 注意：本类**刻意不标记** `@MainActor`。
/// CoreBluetooth 的 delegate 协议（`CBCentralManagerDelegate` 等）是 Objective-C 协议，
/// 若把类标记为 `@MainActor`，其 delegate 方法将无法满足 "nonisolated protocol requirement"，
/// 从而编译失败。这里保持非隔离，并把两个 CB 队列都指定为 `.main`，
/// 保证所有 `@Published` 状态与回调天然发生在主线程。
final class BLEManager: NSObject, ObservableObject {
    enum Mode: String {
        case scanMode
        case advertiseMode
    }

    enum State: String {
        case unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn

        var displayName: String {
            switch self {
            case .unknown: return "初始化中"
            case .resetting: return "重置中"
            case .unsupported: return "设备不支持蓝牙"
            case .unauthorized: return "未授权蓝牙"
            case .poweredOff: return "蓝牙已关闭"
            case .poweredOn: return "蓝牙正常"
            }
        }

        var isUsable: Bool { self == .poweredOn }
    }

    @Published private(set) var state: State = .unknown
    @Published private(set) var isScanning = false
    @Published private(set) var isAdvertising = false
    @Published private(set) var beacons: [BeaconSignal] = []
    @Published private(set) var connectedPeripheral: CBPeripheral?
    @Published private(set) var lastError: String?

    /// 当前模式下最强信标的 RSSI。
    @Published private(set) var strongestRSSI: Int = -127
    @Published private(set) var nearestBeaconName: String = ""

    /// 最近一次蓝牙写入的结果描述（nil 表示尚无写入）。
    @Published private(set) var lastWriteStatus: String?

    private var central: CBCentralManager!
    private var peripheralManager: CBPeripheralManager?
    private var settings = AppSettings.standard
    private var writeCharacteristic: CBCharacteristic?
    private var pendingWrite: Data?

    // MARK: - 生命周期

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [
                CBCentralManagerOptionShowPowerAlertKey: true,
                // 后台恢复：系统在 App 被杀后重启蓝牙中心时回调 willRestoreState。
                CBCentralManagerOptionRestoreIdentifierKey: "com.personal.bydclone.carapp.central"
            ]
        )
    }

    func apply(settings: AppSettings) {
        self.settings = settings.validated()
    }

    // MARK: - 扫描

    func startScanning() {
        guard state.isUsable else { return }
        var uuids: [CBUUID] = []
        let trimmed = settings.beaconServiceUUID.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            uuids = [CBUUID(string: trimmed)]
        }
        central.scanForPeripherals(
            withServices: uuids.isEmpty ? nil : uuids,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        isScanning = true
    }

    func stopScanning() {
        central.stopScan()
        isScanning = false
    }

    // MARK: - 广播（手机即钥匙）

    func startAdvertising() {
        guard state.isUsable else { return }
        if peripheralManager == nil {
            peripheralManager = CBPeripheralManager(
                delegate: self,
                queue: .main,
                options: [
                    CBPeripheralManagerOptionRestoreIdentifierKey: "com.personal.bydclone.carapp.peripheral"
                ]
            )
        }
        updateAdvertisement()
    }

    func stopAdvertising() {
        peripheralManager?.stopAdvertising()
        isAdvertising = false
    }

    private func updateAdvertisement() {
        guard let pm = peripheralManager else { return }
        // 状态未就绪时调用 startAdvertising 会抛异常，必须先守住。
        guard pm.state == .poweredOn else { return }
        let trimmed = settings.advertisedServiceUUID.trimmingCharacters(in: .whitespaces)
        let localName = "\(settings.advertisedNamePrefix)-\(UIDevice.current.identifierForVendor?.uuidString.prefix(8) ?? "0000")"
        var payload: [String: Any] = [
            CBAdvertisementDataLocalNameKey: localName
        ]
        if !trimmed.isEmpty {
            payload[CBAdvertisementDataServiceUUIDsKey] = [CBUUID(string: trimmed)]
        }
        pm.startAdvertising(payload)
        isAdvertising = true
    }

    // MARK: - 连接与写入

    /// 连接到指定信标（用于下发指令）。
    func connect(to beacon: BeaconSignal) {
        guard let peripheral = central.retrievePeripherals(withIdentifiers: [beacon.id]).first else { return }
        central.connect(peripheral, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: true])
    }

    func disconnect() {
        if let p = connectedPeripheral { central.cancelPeripheralConnection(p) }
        connectedPeripheral = nil
        writeCharacteristic = nil
    }

    /// 写入一条指令载荷；未连接时先缓存，连接成功后补发。
    func write(data: Data) {
        guard let characteristic = writeCharacteristic,
              let peripheral = connectedPeripheral else {
            pendingWrite = data
            return
        }
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(data, for: characteristic, type: type)
    }

    private func handleRestoredPeripherals(_ peripherals: [CBPeripheral]) {
        for p in peripherals {
            if p.state == .connected {
                connectedPeripheral = p
                central.connect(p, options: nil)
            }
        }
    }

    // MARK: - 私有

    private func matchesFilter(_ peripheral: CBPeripheral, advertisementData: [String: Any]) -> Bool {
        let filter = settings.beaconNameFilter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !filter.isEmpty else { return true }
        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let devName = peripheral.name ?? ""
        return advName.lowercased().contains(filter) || devName.lowercased().contains(filter)
    }

    private func upsert(peripheral: CBPeripheral, advertisementData: [String: Any], rssi: Int) {
        let name = (peripheral.name ?? "")
        var advUUIDs: [String] = []
        if let raw = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            advUUIDs = raw.map { $0.uuidString }
        }
        let signal = BeaconSignal(
            id: peripheral.identifier,
            name: name.isEmpty ? "未知信标" : name,
            rssi: rssi,
            lastSeen: Date(),
            serviceUUIDs: advUUIDs
        )
        if let idx = beacons.firstIndex(where: { $0.id == peripheral.identifier }) {
            beacons[idx] = signal
        } else {
            beacons.append(signal)
            beacons.sort { $0.rssi > $1.rssi }
        }
        if let best = beacons.max(by: { $0.rssi < $1.rssi }) {
            strongestRSSI = best.rssi
            nearestBeaconName = best.name
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: state = .poweredOn
        case .poweredOff: state = .poweredOff
        case .unauthorized: state = .unauthorized
        case .unsupported: state = .unsupported
        case .resetting: state = .resetting
        default: state = .unknown
        }
        lastError = state.isUsable ? nil : "蓝牙状态异常：\(state.displayName)"
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard matchesFilter(peripheral, advertisementData: advertisementData) else { return }
        upsert(peripheral: peripheral, advertisementData: advertisementData, rssi: RSSI.intValue)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedPeripheral = peripheral
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectedPeripheral = nil
        lastError = "连接失败：\(error?.localizedDescription ?? "未知原因")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectedPeripheral = nil
        writeCharacteristic = nil
        if let error { lastError = "连接断开：\(error.localizedDescription)" }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] {
            handleRestoredPeripherals(peripherals)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error { lastError = "服务发现失败：\(error.localizedDescription)"; return }
        peripheral.services?.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error { lastError = "特征发现失败：\(error.localizedDescription)"; return }
        guard let chars = service.characteristics else { return }
        let wanted = settings.writeCharacteristicUUID.trimmingCharacters(in: .whitespaces)
        if !wanted.isEmpty,
           let match = chars.first(where: { $0.uuid.uuidString.caseInsensitiveCompare(wanted) == .orderedSame }) {
            writeCharacteristic = match
            if let pending = pendingWrite {
                pendingWrite = nil
                write(data: pending)
            }
        } else {
            // 未指定特征时，取第一个可写特征。
            if writeCharacteristic == nil {
                writeCharacteristic = chars.first { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            lastWriteStatus = "写入失败：\(error.localizedDescription)"
            lastError = lastWriteStatus
        } else {
            lastWriteStatus = "写入完成（\(characteristic.uuid.uuidString.prefix(8))…）"
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error { lastError = "读取失败：\(error.localizedDescription)"; return }
        guard let data = characteristic.value else { return }
        lastWriteStatus = "收到响应：" + data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

// MARK: - CBPeripheralManagerDelegate

extension BLEManager: CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        switch peripheral.state {
        case .poweredOn:
            updateAdvertisement()
        case .poweredOff, .unauthorized, .unsupported:
            isAdvertising = false
            lastError = "无法开启蓝牙广播：\(peripheral.state.rawValue)"
        default:
            break
        }
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error {
            isAdvertising = false
            lastError = "广播启动失败：\(error.localizedDescription)"
        } else {
            isAdvertising = true
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, willRestoreState dict: [String: Any]) {
        // 恢复广播状态：键名为平台常量，直接用字面量兼容各版本 SDK
        if let advertising = dict["CBPeripheralManagerRestoredStateAdvertisingDataKey"] as? [String: Any] {
            lastError = nil
            _ = advertising
        }
        updateAdvertisement()
    }
}
