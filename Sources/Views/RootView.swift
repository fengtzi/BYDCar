import SwiftUI

/// 底部标签栏（对齐比亚迪 App 的四大金刚布局）。
struct RootView: View {
    @EnvironmentObject private var app: AppState
    @State private var tab: Tab = .home

    enum Tab: Hashable {
        case home, control, energy, mine
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            AmbientGlow()

            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .home: HomeView()
                    case .control: ControlView()
                    case .energy: EnergyView()
                    case .mine: MineView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                TabBar(selection: $tab)
            }

            if !app.toast.isEmpty {
                VStack {
                    Spacer()
                    Text(app.toast)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
                        .padding(.bottom, 96)
                }
                .transition(.opacity)
                .onAppear {
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        app.toast = ""
                    }
                }
            }
        }
        .sheet(isPresented: $app.showingSettings) {
            SettingsView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.showingLogs) {
            LogView()
                .environmentObject(app)
        }
    }
}

/// 底部导航。
struct TabBar: View {
    @Binding var selection: RootView.Tab

    private let items: [(RootView.Tab, String, String)] = [
        (.home, "首页", "house.fill"),
        (.control, "车控", "switch.2"),
        (.energy, "能量", "bolt.fill"),
        (.mine, "我的", "person.fill")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { selection = item.0 }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.2)
                            .font(.system(size: 18, weight: .medium))
                        Text(item.1)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(selection == item.0 ? Theme.brandBlue : Theme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(
            Rectangle()
                .fill(Theme.bgElevated.opacity(0.98))
                .ignoresSafeArea(edges: .bottom)
                .overlay(
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5),
                    alignment: .top
                )
        )
    }
}
