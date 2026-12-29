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

/// Пункт меню «+»
struct DockAction {
    let title: String
    let symbol: String
    let run: () -> Void
}

/// Нижняя панель: название только у открытого раздела, у остальных значки.
/// Подложка цвета темы переезжает к новому разделу, рядом отдельная кнопка «+»
struct Dock: View {
    let tab: AppTab
    let select: (AppTab) -> Void
    /// Обычное нажатие на «+»
    let add: () -> Void
    /// Меню «+» по удержанию, первый пункт ближе всего к пальцу
    let menu: [DockAction]

    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var space
    /// Сколько раз открывали раздел: от этого подпрыгивает его значок
    @State private var opened: [AppTab: Int] = [:]

    /// Затемняем стекло фоном темы: текст под ним не спорит со значками
    private var glass: Glass { .regular.tint(AppTheme.current.background.opacity(0.5)).interactive() }

    /// Блик по краю: на тёмном фоне стекло без него теряется
    private var rim: LinearGradient {
        LinearGradient(stops: [.init(color: .white.opacity(0.5), location: 0),
                               .init(color: .white.opacity(0.1), location: 0.35),
                               .init(color: .white.opacity(0.06), location: 0.7),
                               .init(color: .white.opacity(0.28), location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases) { item($0) }
            }
            .padding(4)
            .frame(height: 62)
            .glassEffect(glass, in: Capsule())
            .overlay(Capsule().strokeBorder(rim, lineWidth: 0.8).allowsHitTesting(false))

            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .glassEffect(glass, in: Circle())
                .overlay(Circle().strokeBorder(rim, lineWidth: 0.8).allowsHitTesting(false))
                .accessibilityHidden(true)
                .overlay { AddButton(add: add, menu: menu) }
        }
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .sensoryFeedback(.selection, trigger: tab)
        .onChange(of: tab) { _, new in
            if !calm { opened[new, default: 0] += 1 }
        }
    }

    private func item(_ t: AppTab) -> some View {
        let on = t == tab
        return Button { select(t) } label: {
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
            .foregroundStyle(on ? AppTheme.current.onAccent : .white)
            .background {
                if on {
                    Capsule()
                        .fill(accentBlue)
                        .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.22), .clear],
                                                               startPoint: .top, endPoint: .center)))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.6))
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

/// Нажатие «+» и его меню по удержанию. Кнопка из UIKit: только она сообщает, что меню открылось,
/// и в этот момент телефон коротко вибрирует, как при удержании значка на экране «Домой»
private struct AddButton: UIViewRepresentable {
    let add: () -> Void
    let menu: [DockAction]

    func makeUIView(context: Context) -> MenuButton {
        let button = MenuButton(type: .custom)
        button.accessibilityLabel = "Добавить"
        button.preferredMenuElementOrder = .priority
        button.addAction(UIAction { [weak button] _ in button?.add() }, for: .primaryActionTriggered)
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
        button.add = add
        button.items = menu
        // Действия берутся из items в момент нажатия, поэтому открытое меню не пересобирается
        if button.menu == nil {
            button.menu = UIMenu(children: menu.indices.map { i in
                UIAction(title: menu[i].title, image: UIImage(systemName: menu[i].symbol)) { [weak button] _ in
                    button?.items[i].run()
                }
            })
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MenuButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 62, height: 62))
    }

    final class MenuButton: UIButton {
        var add: () -> Void = {}
        var items: [DockAction] = []
        private let haptic = UIImpactFeedbackGenerator(style: .medium)

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            haptic.prepare()
            return super.beginTracking(touch, with: event)
        }

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                             willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                             animator: (any UIContextMenuInteractionAnimating)?) {
            super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
            haptic.impactOccurred()
        }
    }
}
