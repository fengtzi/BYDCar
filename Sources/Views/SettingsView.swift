import SwiftUI

/// 无感解锁设置页。
struct SettingsView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    modeCard
                    thresholdCard
                    beaconCard
                    channelCard
                    behaviorCard
                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .background(Theme.bg)
            .navigationTitle("无感解锁设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.brandBlue)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // 工作模式
    private var modeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "工作模式", subtitle: "选择手机与车辆的通信角色")
            ForEach(ProximityMode.allCases) { mode in
                Button {
                    app.settings.proximityMode = mode
                    app.applyProximityMode()
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: app.settings.proximityMode == mode ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 18))
                            .foregroundStyle(app.settings.proximityMode == mode ? Theme.brandBlue : Theme.textTertiary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(mode.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text(mode.detail)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .cardStyle()
    }

    // 阈值
    private var thresholdCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "距离阈值", subtitle: "信号越强代表距离越近（dBm）")

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("靠近解锁阈值").font(.system(size: 14)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(app.settings.unlockRSSIThreshold) dBm")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.ok)
                }
                Slider(value: Binding(
                    get: { Double(app.settings.unlockRSSIThreshold) },
                    set: { app.settings.unlockRSSIThreshold = Int($0) }
                ), in: -90 ... -35, step: 1)
                .tint(Theme.brandBlue)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("远离上锁阈值").font(.system(size: 14)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(app.settings.lockRSSIThreshold) dBm")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.warn)
                }
                Slider(value: Binding(
                    get: { Double(app.settings.lockRSSIThreshold) },
                    set: { app.settings.lockRSSIThreshold = Int($0) }
                ), in: -100 ... -45, step: 1)
                .tint(Theme.brandBlue)
            }

            Text("上锁阈值应低于解锁阈值形成滞回区间，避免信号抖动造成反复开锁。当前区间宽度：\(app.settings.unlockRSSIThreshold - app.settings.lockRSSIThreshold) dBm")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().overlay(Color.white.opacity(0.08))

            stepperRow("靠近确认延时", value: Binding(
                get: { app.settings.unlockDelaySeconds },
                set: { app.settings.unlockDelaySeconds = $0 }
            ), range: 0 ... 15, step: 0.5, unit: "秒")

            stepperRow("远离确认延时", value: Binding(
                get: { app.settings.lockDelaySeconds },
                set: { app.settings.lockDelaySeconds = $0 }
            ), range: 0 ... 120, step: 5, unit: "秒")

            stepperRow("动作冷却间隔", value: Binding(
                get: { app.settings.actionCooldownSeconds },
                set: { app.settings.actionCooldownSeconds = $0 }
            ), range: 0 ... 60, step: 1, unit: "秒")
        }
        .cardStyle()
    }

    // 信标配置
    private var beaconCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "信标配置", subtitle: "识别要监听的蓝牙设备")

            labeledField("目标 Service UUID", text: Binding(
                get: { app.settings.beaconServiceUUID },
                set: { app.settings.beaconServiceUUID = $0 }
            ), placeholder: "留空扫描全部")

            labeledField("广播名过滤", text: Binding(
                get: { app.settings.beaconNameFilter },
                set: { app.settings.beaconNameFilter = $0 }
            ), placeholder: "如 BYD-Key")

            if app.settings.proximityMode == .advertiseBeacon {
                labeledField("广播 Service UUID", text: Binding(
                    get: { app.settings.advertisedServiceUUID },
                    set: { app.settings.advertisedServiceUUID = $0 }
                ), placeholder: "FFF0")

                labeledField("广播名前缀", text: Binding(
                    get: { app.settings.advertisedNamePrefix },
                    set: { app.settings.advertisedNamePrefix = $0 }
                ), placeholder: "BYDKey")
            }

            if !app.discoveredBeacons.isEmpty {
                Divider().overlay(Color.white.opacity(0.08))
                Text("已发现信标").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textSecondary)
                ForEach(app.discoveredBeacons.prefix(5)) { beacon in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(beacon.name).font(.system(size: 13)).foregroundStyle(Theme.textPrimary)
                            Text(beacon.serviceUUIDs.joined(separator: ", "))
                                .font(.system(size: 10)).foregroundStyle(Theme.textTertiary)
                        }
                        Spacer()
                        Text("\(beacon.rssi) dBm")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .cardStyle()
    }

    // 下发通道
    private var channelCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "下发通道", subtitle: "决定解锁动作如何真正执行")

            Picker("通道", selection: Binding(
                get: { app.settings.dispatchChannel },
                set: { newValue in
                    app.settings.dispatchChannel = newValue
                    app.dispatcher.apply(settings: app.settings)
                }
            )) {
                ForEach(DispatchChannel.allCases) { channel in
                    Text(channel.title).tag(channel)
                }
            }
            .pickerStyle(.segmented)

            switch app.settings.dispatchChannel {
            case .mock:
                Text("演示模式：仅在 App 内模拟，不会对车辆发送任何指令。用于验证 UI 与判定逻辑。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            case .bluetooth:
                labeledField("写入 Characteristic UUID", text: Binding(
                    get: { app.settings.writeCharacteristicUUID },
                    set: { app.settings.writeCharacteristicUUID = $0 }
                ), placeholder: "留空取第一个可写特征")
                labeledField("解锁载荷 (Hex)", text: Binding(
                    get: { app.settings.unlockPayloadHex },
                    set: { app.settings.unlockPayloadHex = $0 }
                ), placeholder: "A1")
                labeledField("上锁载荷 (Hex)", text: Binding(
                    get: { app.settings.lockPayloadHex },
                    set: { app.settings.lockPayloadHex = $0 }
                ), placeholder: "A2")
            case .http:
                labeledField("网关地址", text: Binding(
                    get: { app.settings.gatewayBaseURL },
                    set: { app.settings.gatewayBaseURL = $0 }
                ), placeholder: "http://192.168.1.10:8080")
                labeledField("解锁接口路径", text: Binding(
                    get: { app.settings.gatewayUnlockPath },
                    set: { app.settings.gatewayUnlockPath = $0 }
                ), placeholder: "/api/vehicle/unlock")
                labeledField("上锁接口路径", text: Binding(
                    get: { app.settings.gatewayLockPath },
                    set: { app.settings.gatewayLockPath = $0 }
                ), placeholder: "/api/vehicle/lock")
                labeledField("访问令牌", text: Binding(
                    get: { app.settings.gatewayToken },
                    set: { app.settings.gatewayToken = $0 }
                ), placeholder: "Bearer Token（存于 Keychain）", isSecure: true)
            }
        }
        .cardStyle()
    }

    // 行为开关
    private var behaviorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "行为")

            Toggle(isOn: Binding(
                get: { app.settings.autoUnlockEnabled },
                set: { app.settings.autoUnlockEnabled = $0 }
            )) {
                Text("靠近时自动解锁").font(.system(size: 15)).foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.brandBlue)

            Toggle(isOn: Binding(
                get: { app.settings.autoLockEnabled },
                set: { app.settings.autoLockEnabled = $0 }
            )) {
                Text("远离时自动上锁").font(.system(size: 15)).foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.brandBlue)

            Toggle(isOn: Binding(
                get: { app.settings.hapticsEnabled },
                set: { app.settings.hapticsEnabled = $0 }
            )) {
                Text("触觉反馈").font(.system(size: 15)).foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.brandBlue)

            Toggle(isOn: Binding(
                get: { app.settings.demoMode },
                set: { app.settings.demoMode = $0 }
            )) {
                Text("演示数据（模拟电量/温度变化）").font(.system(size: 15)).foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.brandBlue)
        }
        .cardStyle()
    }

    // MARK: - 组件

    private func labeledField(_ title: String, text: Binding<String>, placeholder: String, isSecure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 14, design: isSecure ? .monospaced : .default))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
    }

    private func stepperRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        HStack {
            Text(title).font(.system(size: 14)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Stepper(
                value: value,
                in: range,
                step: step
            ) {
                Text("\(value.wrappedValue, specifier: step < 1 ? "%.1f" : "%.0f") \(unit)")
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textPrimary)
            }
            .labelsHidden()
            Text("\(value.wrappedValue, specifier: step < 1 ? "%.1f" : "%.0f") \(unit)")
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 62, alignment: .trailing)
        }
    }
}
