import SwiftUI

/// 首页：车辆状态 + 大圆锁车键 + 无感解锁卡片。
struct HomeView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                header
                vehicleCard
                lockControl
                proximityCard
                quickActions
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    // 顶部标题栏
    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(app.vehicle.nickname)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(app.vehicle.plate)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer()
            HStack(spacing: 10) {
                Button {
                    app.showingLogs = true
                } label: {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)

                Button {
                    app.showingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // 车辆概览卡片
    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(app.vehicle.modelName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                StatusChip(
                    text: app.vehicle.isLocked ? "已上锁" : "已解锁",
                    color: app.vehicle.isLocked ? Theme.ok : Theme.warn,
                    filled: !app.vehicle.isLocked
                )
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(app.vehicle.batteryPercent))%")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("剩余电量")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(app.vehicle.rangeKm)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("续航里程 km")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }

                Spacer()

                CarSilhouette(locked: app.vehicle.isLocked)
                    .frame(width: 118, height: 66)
            }

            HStack(spacing: 8) {
                statePill("车门", closed: app.vehicle.allDoorsClosed)
                statePill("后备箱", closed: !app.vehicle.trunkOpen)
                statePill("车窗", closed: !app.vehicle.windowsOpen)
            }
        }
        .cardStyle()
    }

    private func statePill(_ title: String, closed: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: closed ? "checkmark" : "exclamationmark")
                .font(.system(size: 9, weight: .bold))
            Text(title)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(closed ? Theme.ok : Theme.warn)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill((closed ? Theme.ok : Theme.warn).opacity(0.14)))
    }

    // 大圆锁车键
    private var lockControl: some View {
        VStack(spacing: 14) {
            ZStack {
                // 外圈光环
                Circle()
                    .stroke(
                        (app.vehicle.isLocked ? Theme.brandBlue : Theme.warn).opacity(0.28),
                        lineWidth: 10
                    )
                    .frame(width: 190, height: 190)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: app.vehicle.isLocked
                            ? [Theme.brandBlue, Theme.brandBlueSoft]
                            : [Theme.warn.opacity(0.95), Theme.warn.opacity(0.65)],
                            center: .topLeading,
                            startRadius: 12,
                            endRadius: 110
                        )
                    )
                    .frame(width: 156, height: 156)
                    .shadow(color: (app.vehicle.isLocked ? Theme.brandBlue : Theme.warn).opacity(0.45), radius: 22, y: 8)

                VStack(spacing: 8) {
                    Image(systemName: app.vehicle.isLocked ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(.white)
                    Text(app.vehicle.isLocked ? "点击解锁" : "点击上锁")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                }
            }
            .onTapGesture { app.toggleLock() }

            Text(app.lastAutoAction.isEmpty ? "轻触主键可手动开锁 / 上锁" : app.lastAutoAction)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    // 无感解锁卡片
    private var proximityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: "蓝牙无感解锁",
                subtitle: "靠近自动开门，远离自动落锁"
            ) {
                StatusChip(
                    text: app.proximityState.displayName,
                    color: proximityColor
                )
            }

            // RSSI 强度条
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("信号强度")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(app.strongestRSSI) dBm")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.danger, Theme.warn, Theme.ok], startPoint: .leading, endPoint: .trailing))
                            .frame(width: rssiWidth(container: geo.size.width))
                    }
                }
                .frame(height: 6)
            }

            InfoRow(label: "解锁阈值", value: "\(app.settings.unlockRSSIThreshold) dBm")
            InfoRow(label: "上锁阈值", value: "\(app.settings.lockRSSIThreshold) dBm")
            InfoRow(label: "目标信标", value: app.nearestBeaconName.isEmpty ? "未发现" : app.nearestBeaconName)

            Button {
                app.toggleAutoProximity()
            } label: {
                HStack {
                    Image(systemName: app.isAutoProximityRunning ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                    Text(app.isAutoProximityRunning ? "关闭无感监听" : "开启无感监听")
                    Spacer()
                    Text(app.isAutoProximityRunning ? "运行中" : "已停止")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(app.isAutoProximityRunning ? Theme.ok : Theme.textTertiary)
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
        .cardStyle()
    }

    private var proximityColor: Color {
        switch app.proximityState {
        case .unknown: return Theme.textTertiary
        case .near: return Theme.ok
        case .far: return Theme.textSecondary
        }
    }

    private func rssiWidth(container: CGFloat) -> CGFloat {
        let rssi = Double(app.strongestRSSI)
        let lowerBound = -95.0
        let upperBound = -45.0
        let ratio = (rssi - lowerBound) / (upperBound - lowerBound)
        let clamped = Swift.min(Swift.max(ratio, 0.02), 1.0)
        return container * CGFloat(clamped)
    }

    // 快捷功能
    private var quickActions: some View {
        HStack(spacing: 12) {
            quickAction("空调", system: "fan.fill", active: app.vehicle.acOn) {
                app.vehicle.acOn.toggle()
                Task { await app.execute(app.vehicle.acOn ? .startClimate : .stopClimate) }
            }
            quickAction("充电", system: "bolt.car.fill", active: app.vehicle.charging) {
                app.vehicle.charging.toggle()
                Task { await app.execute(app.vehicle.charging ? .startCharging : .stopCharging) }
            }
            quickAction("寻车", system: "car.bell.fill", active: false) {
                Task { await app.execute(.findVehicle) }
            }
            quickAction("座椅", system: "seatbelt", active: app.vehicle.seatHeatLevel > 0) {
                app.vehicle.seatHeatLevel = app.vehicle.seatHeatLevel > 0 ? 0 : 3
                Task { await app.execute(.toggleSeatHeat) }
            }
        }
    }

    private func quickAction(_ title: String, system: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: system)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(active ? Theme.brandBlue : Theme.textSecondary)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(active ? Theme.brandBlue.opacity(0.16) : Theme.card))
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// 简化的车辆剪影。
struct CarSilhouette: View {
    var locked: Bool = true

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            var path = Path()
            path.move(to: CGPoint(x: w * 0.04, y: h * 0.68))
            path.addQuadCurve(to: CGPoint(x: w * 0.20, y: h * 0.40), control: CGPoint(x: w * 0.10, y: h * 0.66))
            path.addQuadCurve(to: CGPoint(x: w * 0.66, y: h * 0.34), control: CGPoint(x: w * 0.38, y: h * 0.22))
            path.addQuadCurve(to: CGPoint(x: w * 0.96, y: h * 0.62), control: CGPoint(x: w * 0.86, y: h * 0.40))
            path.addLine(to: CGPoint(x: w * 0.96, y: h * 0.74))
            path.addLine(to: CGPoint(x: w * 0.04, y: h * 0.74))
            path.closeSubpath()

            context.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [Theme.brandBlue.opacity(0.85), Theme.brandBlueSoft.opacity(0.55)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: w, y: h)
                )
            )

            // 车轮
            for x in [w * 0.26, w * 0.74] {
                let rect = CGRect(x: x - h * 0.11, y: h * 0.66, width: h * 0.22, height: h * 0.22)
                context.fill(Path(ellipseIn: rect), with: .color(Color.black.opacity(0.75)))
                context.stroke(Path(ellipseIn: rect.insetBy(dx: h * 0.07, dy: h * 0.07)), with: .color(Color.white.opacity(0.35)), lineWidth: 1.5)
            }
        }
        .opacity(0.92)
    }
}
