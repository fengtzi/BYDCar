import Foundation
import Combine
import CoreBluetooth

/// 指令下发器：把 `VehicleCommand` 转换为实际动作。
///
/// 标记为 `@MainActor`：所有 `@Published` 状态（isBusy / lastResult / history）只在主线程更新。
@MainActor
final class CommandDispatcher: ObservableObject {
    @Published private(set) var isBusy = false
    @Published private(set) var lastResult: CommandResult?
    /// 下发历史（新的在前），用于 UI 展示与排障。
    @Published private(set) var history: [DispatchRecord] = []

    struct DispatchRecord: Identifiable, Equatable {
        let id = UUID()
        let command: VehicleCommand
        let result: CommandResult
        let timestamp: Date
        let channel: DispatchChannel
    }

    private var settings = AppSettings.standard
    private weak var ble: BLEManager?
    private let session: URLSession

    init(ble: BLEManager) {
        self.ble = ble
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    func apply(settings: AppSettings) {
        self.settings = settings.validated()
    }

    /// 下发指令。
    func dispatch(_ command: VehicleCommand, payload: [String: Any] = [:]) async -> CommandResult {
        isBusy = true
        defer { isBusy = false }

        let result: CommandResult
        switch settings.dispatchChannel {
        case .mock:
            result = .success("演示模式：已模拟执行「\(command.displayName)」")
        case .bluetooth:
            result = dispatchBluetooth(command)
        case .http:
            result = await dispatchHTTP(command, payload: payload)
        }

        lastResult = result
        history.insert(
            DispatchRecord(command: command, result: result, timestamp: Date(), channel: settings.dispatchChannel),
            at: 0
        )
        if history.count > 100 { history.removeLast(history.count - 100) }
        return result
    }

    // MARK: - 蓝牙写入

    private func dispatchBluetooth(_ command: VehicleCommand) -> CommandResult {
        guard let ble else { return .failure("蓝牙管理器不可用") }
        let hex: String
        switch command {
        case .unlock: hex = settings.unlockPayloadHex
        case .lock: hex = settings.lockPayloadHex
        default: return .skipped("「\(command.displayName)」暂不支持蓝牙写入通道")
        }
        let bytes = Self.hexToBytes(hex)
        guard !bytes.isEmpty else { return .failure("载荷无效：\(hex)") }
        ble.write(data: Data(bytes))
        return .success("已通过蓝牙写入「\(command.displayName)」")
    }

    // MARK: - HTTP 网关

    private func dispatchHTTP(_ command: VehicleCommand, payload: [String: Any]) async -> CommandResult {
        let base = settings.gatewayBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, let url = URL(string: base) else {
            return .failure("网关地址无效")
        }
        let path: String
        switch command {
        case .unlock: path = settings.gatewayUnlockPath
        case .lock: path = settings.gatewayLockPath
        default: return .skipped("「\(command.displayName)」暂不支持 HTTP 通道")
        }
        guard let full = URL(string: path, relativeTo: url) else { return .failure("接口路径无效") }

        var body: [String: Any] = payload
        body["command"] = command.rawValue
        body["timestamp"] = ISO8601DateFormatter().string(from: Date())

        var request = URLRequest(url: full)
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = settings.gatewayToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard (200..<300).contains(code) else {
                let text = String(data: data, encoding: .utf8) ?? ""
                return .failure("网关返回 \(code)：\(text.prefix(120))")
            }
            return .success("网关已执行「\(command.displayName)」")
        } catch {
            return .failure("请求失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 工具

    /// 十六进制字符串 -> 字节数组。纯函数，非隔离，供测试直接调用。
    static func hexToBytes(_ hex: String) -> [UInt8] {
        HexCodec.bytes(from: hex)
    }
}

/// 十六进制编解码工具（不依赖任何 actor 隔离）。
enum HexCodec {
    /// "A1 b2" -> [0xA1, 0xB2]；奇数长度或非法字符返回空数组。
    static func bytes(from hex: String) -> [UInt8] {
        let cleaned = hex.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "0x", with: "", options: .caseInsensitive)
        guard cleaned.count % 2 == 0, !cleaned.isEmpty else { return [] }
        var bytes: [UInt8] = []
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else { return [] }
            bytes.append(byte)
            index = next
        }
        return bytes
    }
}
