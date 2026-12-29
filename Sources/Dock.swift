import SwiftUI

/// Разделы приложения в том порядке, в котором стоят в доке
enum AppTab: Int, CaseIterable, Identifiable {
    case payments, expenses, goals, debts, auto
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .payments: "Платежи"
        case .expenses: "Расходы"
        case .goals: "Цели"
        case .debts: "Долги"
        case .auto: "Авто"
        }
    }

    var icon: String {
        switch self {
        case .payments: "TabPayments"
        case .expenses: "TabExpenses"
        case .goals: "TabGoals"
        case .debts: "TabDebts"
        case .auto: "TabAuto"
        }
    }
}

/// Место под доком в конце прокрутки: он лежит поверх экранов
let dockSpace: CGFloat = 78

extension EnvironmentValues {
    /// Растёт, когда нажали на уже открытый раздел: он возвращается в начало
    @Entry var tabTap: Int = 0
}

/// Прокрутка раздела: повторное нажатие на его значок в доке возвращает наверх
private struct RootScroll: ViewModifier {
    @Environment(\.tabTap) private var tap
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: tap) { withAnimation(.snappy) { position.scrollTo(edge: .top) } }
    }
}

extension View {
    func rootScroll() -> some View { modifier(RootScroll()) }
}

/// Нижняя панель: название только у открытого раздела, у остальных значки.
/// Стеклянная подложка переезжает к новому разделу, рядом отдельная кнопка «+»
struct Dock<Items: View>: View {
    let tab: AppTab
    let select: (AppTab) -> Void
    /// Обычное нажатие на «+»
    let add: () -> Void
    /// Меню «+» по удержанию
    @ViewBuilder let menu: Items

    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var space
    /// Сколько раз открывали раздел: от этого подпрыгивает его значок
    @State private var opened: [AppTab: Int] = [:]

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases) { item($0) }
            }
            .padding(4)
            .frame(height: 62)
            .glassEffect(.regular, in: Capsule())

            Menu {
                menu
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .contentShape(Circle())
            } primaryAction: {
                add()
            }
            .menuOrder(.priority)
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .accessibilityLabel("Добавить")
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .sensoryFeedback(.selection, trigger: tab)
    }

    private func item(_ t: AppTab) -> some View {
        let on = t == tab
        return Button {
            if !on && !calm { opened[t, default: 0] += 1 }
            select(t)
        } label: {
            HStack(spacing: 6) {
                Image(t.icon)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .keyframeAnimator(initialValue: 1.0, trigger: opened[t, default: 0]) { view, scale in
                        view.scaleEffect(scale)
                    } keyframes: { _ in
                        CubicKeyframe(0.82, duration: 0.08)
                        SpringKeyframe(1.0, duration: 0.4, spring: .bouncy)
                    }
                if on {
                    Text(t.title)
                        .font(.system(size: 13, weight: .semibold))
                        .fixedSize()
                        .transition(.opacity.combined(with: .scale(scale: 0.7, anchor: .leading)))
                }
            }
            .padding(.horizontal, on ? 14 : 0)
            .frame(maxWidth: on ? nil : .infinity)
            .frame(height: 54)
            .foregroundStyle(on ? accentBlue : .white)
            .background {
                if on {
                    Capsule()
                        .fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.08)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
                        .matchedGeometryEffect(id: "selected", in: space)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
