import SwiftUI

/// 全局视觉规范：对齐比亚迪官方 App 的深色车控风格。
enum Theme {
    static let bg = Color(red: 0.043, green: 0.055, blue: 0.086)
    static let bgElevated = Color(red: 0.078, green: 0.094, blue: 0.137)
    static let card = Color(red: 0.106, green: 0.125, blue: 0.176)
    static let cardStroke = Color.white.opacity(0.07)
    static let brandBlue = Color(red: 0.043, green: 0.494, blue: 0.925)
    static let brandBlueSoft = Color(red: 0.086, green: 0.310, blue: 0.612)
    static let accent = Color(red: 0.918, green: 0.310, blue: 0.129)
    static let ok = Color(red: 0.180, green: 0.788, blue: 0.451)
    static let warn = Color(red: 0.976, green: 0.686, blue: 0.157)
    static let danger = Color(red: 0.902, green: 0.275, blue: 0.259)
    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.62)
    static let textTertiary = Color.white.opacity(0.38)
}

/// 统一的卡片容器。
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(Theme.cardStroke, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        modifier(CardBackground(padding: padding, radius: radius))
    }
}

/// 顶部渐变光晕，模拟车控页的氛围背景。
struct AmbientGlow: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.brandBlue.opacity(0.28), Color.clear],
                startPoint: .top,
                endPoint: .center
            )
            .frame(height: 320)
            .blur(radius: 40)
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

/// 小标题 + 右侧附加内容。
struct SectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    private let trailing: () -> Trailing

    init(title: String, subtitle: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle, trailing: { EmptyView() })
    }
}

/// 状态胶囊。
struct StatusChip: View {
    let text: String
    var color: Color = Theme.brandBlue
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(filled ? Color.white : color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(filled ? color : color.opacity(0.14))
            )
    }
}

/// 圆形图标按钮。
struct RoundIconButton: View {
    let systemName: String
    var size: CGFloat = 44
    var tint: Color = Theme.brandBlue
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(tint.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }
}

/// 键值行。
struct InfoRow: View {
    let label: String
    let value: String
    var valueColor: Color = Theme.textPrimary

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(valueColor)
        }
    }
}
