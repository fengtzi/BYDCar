import SwiftUI
import Foundation

/// 车控页：空调、门窗、灯光等。
struct ControlView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                SectionHeader(title: "车控", subtitle: app.vehicle.plate)
                    .padding(.horizontal, 16)

                // 空调
                VStack(alignment: .leading, spacing: 16) {
                    SectionHeader(title: "空调", subtitle: "车内温度 \(String(format: "%.1f", app.vehicle.cabinTemp))℃") {
                        StatusChip(text: app.vehicle.acOn ? "制冷中" : "已关闭", color: app.vehicle.acOn ? Theme.brandBlue : Theme.textTertiary)
                    }

                    HStack(spacing: 20) {
                        RoundIconButton(systemName: "minus", tint: Theme.brandBlue) {
                            app.vehicle.acTargetTemp = max(16, app.vehicle.acTargetTemp - 1)
                            Task { await app.execute(.setClimateTemp) }
                        }
                        VStack(spacing: 2) {
                            Text("\(Int(app.vehicle.acTargetTemp))")
                                .font(.system(size: 44, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                            Text("目标温度 ℃")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        RoundIconButton(systemName: "plus", tint: Theme.brandBlue) {
                            app.vehicle.acTargetTemp = min(30, app.vehicle.acTargetTemp + 1)
                            Task { await app.execute(.setClimateTemp) }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    Toggle(isOn: Binding(
                        get: { app.vehicle.acOn },
                        set: { newValue in
                            app.vehicle.acOn = newValue
                            Task { await app.execute(newValue ? .startClimate : .stopClimate) }
                        }
                    )) {
                        Text("A/C 制冷")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .tint(Theme.brandBlue)

                    Toggle(isOn: Binding(
                        get: { app.vehicle.seatHeatLevel > 0 },
                        set: { newValue in
                            app.vehicle.seatHeatLevel = newValue ? 3 : 0
                            Task { await app.execute(.toggleSeatHeat) }
                        }
                    )) {
                        Text("座椅加热")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .tint(Theme.brandBlue)
                }
                .cardStyle()
                .padding(.horizontal, 16)

                // 门窗与灯光
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "门窗与灯光")
                    Toggle(isOn: Binding(
                        get: { !app.vehicle.windowsOpen },
                        set: { newValue in app.vehicle.windowsOpen = !newValue }
                    )) {
                        Text("车窗已关闭")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .tint(Theme.brandBlue)

                    Toggle(isOn: Binding(
                        get: { !app.vehicle.trunkOpen },
                        set: { newValue in app.vehicle.trunkOpen = !newValue }
                    )) {
                        Text("后备箱已关闭")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .tint(Theme.brandBlue)
                }
                .cardStyle()
                .padding(.horizontal, 16)

                Spacer(minLength: 12)
            }
            .padding(.top, 8)
        }
    }
}
