import SwiftUI

/// 运行日志页。
struct LogView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if app.log.entries.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 34))
                            .foregroundStyle(Theme.textTertiary)
                        Text("暂无日志")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(app.log.entries) { entry in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: entry.level.symbol)
                                        .font(.system(size: 12))
                                        .foregroundStyle(color(for: entry.level))
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.message)
                                            .font(.system(size: 13))
                                            .foregroundStyle(Theme.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text(timeString(entry.timestamp))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(Theme.textTertiary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(Theme.bg)
            .navigationTitle("运行日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("清空") {
                        app.log.clear()
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.danger)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.brandBlue)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func color(for level: LogEntry.Level) -> Color {
        switch level {
        case .info: return Theme.textSecondary
        case .success: return Theme.ok
        case .warning: return Theme.warn
        case .error: return Theme.danger
        }
    }

    private func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss"
        return f.string(from: date)
    }
}
