import Foundation
import Combine

/// 运行日志条目。
struct LogEntry: Identifiable, Equatable {
    enum Level: String {
        case info, success, warning, error

        var symbol: String {
            switch self {
            case .info: return "info.circle"
            case .success: return "checkmark.circle"
            case .warning: return "exclamationmark.triangle"
            case .error: return "xmark.octagon"
            }
        }
    }

    let id = UUID()
    let timestamp: Date
    let level: Level
    let message: String
}

/// 轻量级日志中心，内存保存最近 300 条。
///
/// 标记为 `@MainActor`：所有写入都发生在主线程，避免 UI 更新跨线程。
@MainActor
final class LogCenter: ObservableObject {
    @Published private(set) var entries: [LogEntry] = []

    func log(_ message: String, level: LogEntry.Level = .info) {
        entries.insert(LogEntry(timestamp: Date(), level: level, message: message), at: 0)
        if entries.count > 300 { entries.removeLast(entries.count - 300) }
    }

    func clear() {
        entries.removeAll()
    }

    func exportText() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return entries.reversed().map { entry in
            "[\(formatter.string(from: entry.timestamp))] [\(entry.level.rawValue.uppercased())] \(entry.message)"
        }.joined(separator: "\n")
    }
}
