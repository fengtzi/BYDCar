import SwiftUI

/// 能量页：电量、续航、充电控制。
struct EnergyView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                SectionHeader(title: "能量", subtitle: "实时用电与补能")
                    .padding(.horizontal, 16)

                // 电量环
                VStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.08), lineWidth: 18)
                            .frame(width: 210, height: 210)
                        Circle()
                            .trim(from: 0, to: CGFloat(app.vehicle.batteryPercent / 100))
                            .stroke(
                                AngularGradient(
                                    colors: [Theme.ok, Theme.brandBlue, Theme.ok],
                                    center: .center
                                ),
                                style: StrokeStyle(lineWidth: 18, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 210, height: 210)
                            .animation(.easeInOut(duration: 0.6), value: app.vehicle.batteryPercent)

                        VStack(spacing: 4) {
                            Text("\(Int(app.vehicle.batteryPercent))")
                                .font(.system(size: 54, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                            Text("%")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Theme.textTertiary)
                            Text(app.vehicle.charging ? "充电中" : "剩余电量")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            app.vehicle.charging.toggle()
                            Task { await app.execute(app.vehicle.charging ? .startCharging : .stopCharging) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: app.vehicle.charging ? "stop.fill" : "bolt.fill")
                                Text(app.vehicle.charging ? "停止充电" : "开始充电")
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 11)
                            .background(Capsule().fill(app.vehicle.charging ? Theme.danger : Theme.brandBlue))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .cardStyle(padding: 22)
                .padding(.horizontal, 16)

                // 数据明细
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "数据明细")
                    InfoRow(label: "续航里程", value: "\(app.vehicle.rangeKm) km")
                    InfoRow(label: "累计里程", value: "\(app.vehicle.mileageKm) km")
                    InfoRow(label: "电池温度", value: "\(Int(28 + app.vehicle.batteryPercent / 12))℃")
                    InfoRow(label: "瞬时功耗", value: app.vehicle.charging ? "12.4 kW" : "0.0 kW")
                    InfoRow(label: "更新时间", value: formatted(app.vehicle.updatedAt))
                }
                .cardStyle()
                .padding(.horizontal, 16)

                Spacer(minLength: 12)
            }
            .padding(.top, 8)
        }
    }

    private func formatted(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }
}
