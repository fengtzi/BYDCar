import SwiftUI

/// 我的页：设置入口与设备信息。
struct MineView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                SectionHeader(title: "我的", subtitle: "车辆与无感设置")
                    .padding(.horizontal, 16)

                // 车辆信息
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "车辆信息")
                    InfoRow(label: "车牌", value: app.vehicle.plate)
                    InfoRow(label: "车型", value: app.vehicle.modelName)
                    InfoRow(label: "昵称", value: app.vehicle.nickname)
                }
                .cardStyle()
                .padding(.horizontal, 16)

                // 无感设置入口
                Button {
                    app.showingSettings = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.system(size: 18))
                            .foregroundStyle(Theme.brandBlue)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Theme.brandBlue.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("蓝牙无感解锁设置")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text("阈值、延时、通道与网关")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .cardStyle()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)

                Button {
                    app.showingLogs = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 18))
                            .foregroundStyle(Theme.brandBlue)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Theme.brandBlue.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("运行日志")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(app.log.entries.count) 条记录")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .cardStyle()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)

                // 设备状态
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "设备状态") {
                        StatusChip(
                            text: app.bluetoothState.displayName,
                            color: app.bluetoothState.isUsable ? Theme.ok : Theme.danger
                        )
                    }
                    InfoRow(label: "蓝牙模式", value: app.settings.proximityMode.title)
                    InfoRow(label: "下发通道", value: app.settings.dispatchChannel.title)
                    InfoRow(label: "扫描状态", value: app.isScanning ? "扫描中" : "已停止")
                    InfoRow(label: "广播状态", value: app.isAdvertising ? "广播中" : "已停止")
                    InfoRow(label: "已发现信标", value: "\(app.discoveredBeacons.count) 个")
                }
                .cardStyle()
                .padding(.horizontal, 16)

                // 免责说明
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "使用说明")
                    Text("本 App 为个人自用的仿制车控工具。比亚迪原厂「手机蓝牙钥匙」使用未公开的私有加密协议，无法在缺少官方协议与车机证书的情况下复刻；此处实现的方案是通用无感方案：通过 BLE 信标强度判定距离，命中后调用自建网关 / 蓝牙中继执行实际开锁上锁。请仅用于自己的车辆。")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                        .lineSpacing(3)
                }
                .cardStyle()
                .padding(.horizontal, 16)

                Spacer(minLength: 12)
            }
            .padding(.top, 8)
        }
    }
}
