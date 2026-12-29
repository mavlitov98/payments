import SwiftUI
import UIKit

/// Какой раздел открыт и где сейчас экраны. Живёт отдельно от RootView: при переходах и пока палец
/// движется, меняется только место экранов. Сами они не пересчитываются, иначе анимация замирает
@MainActor
@Observable
final class Sections {
    private(set) var tab: AppTab = .payments
    /// Сколько раз нажали на уже открытый раздел
    private(set) var taps: [AppTab: Int] = [:]
    /// Экраны стоят в ряд: палец на экране или ряд ещё доезжает
    private(set) var active = false
    private(set) var dx: CGFloat = 0
    private(set) var width: CGFloat = 0
    /// Разделы, где открыта вложенная страница: там свайп вправо — это «назад»
    @ObservationIgnored var nested: Set<AppTab> = []
    /// Номер движения: конец прошлого не должен сбросить начатое новое
    @ObservationIgnored private var run = 0
    /// Сдвиг, с которого палец подхватил ещё едущий ряд
    @ObservationIgnored private var base: CGFloat = 0
    @ObservationIgnored private var settling: (from: CGFloat, velocity: CGFloat, start: Date)?

    private static let duration = 0.36
    private static let spring = Spring(duration: duration, bounce: 0)

    /// Открыть нажатием в доке
    func open(_ t: AppTab, calm: Bool) {
        stop()
        if t == tab { return taps[t, default: 0] += 1 }
        withAnimation(calm ? .easeInOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.2)) { tab = t }
    }

    /// Открыть сразу, без анимации: ссылка из виджета
    func show(_ t: AppTab) {
        stop()
        tab = t
    }

    func begin(width: CGFloat) {
        base = active ? residual : 0
        run += 1
        settling = nil
        self.width = width
        dx = base
        active = true
    }

    /// За крайними разделами экран идёт за пальцем туго
    func move(_ translation: CGFloat) {
        let x = base + translation
        dx = neighbour(x) == nil ? x * 0.22 : x
    }

    func end(translation: CGFloat, velocity: CGFloat) {
        // Быстрый взмах решает сам, даже если прошлый переход ещё не доехал
        let flick = abs(velocity) > 350 && velocity * translation > 0 && (velocity * dx > 0 || base != 0)
        let far = abs(dx) > width * 0.4 && abs(velocity) < 350
        let target = flick ? neighbour(velocity) : far ? neighbour(dx) : nil

        // Насколько ряд не доехал до нового места; скорость пальца переходит в анимацию
        let from = dx + CGFloat((target ?? tab).rawValue - tab.rawValue) * width
        let limit = CGFloat(2 * Double.pi / Self.duration * 0.8)
        let speed: CGFloat = abs(from) < 1 ? 0 : min(max(-velocity / from, 0), limit)
        settling = (from, speed, .now)
        run += 1
        let mine = run
        withAnimation(.interpolatingSpring(duration: Self.duration, bounce: 0, initialVelocity: Double(speed))) {
            if let target { tab = target }
            dx = 0
        } completion: {
            if self.run == mine { self.stop() }
        }
    }

    private func stop() {
        run += 1
        settling = nil
        base = 0
        if active { active = false }
        if dx != 0 { dx = 0 }
    }

    /// Где ряд прямо сейчас, если он ещё едет
    private var residual: CGFloat {
        guard let settling else { return dx }
        let done = Self.spring.value(target: 1.0, initialVelocity: Double(settling.velocity),
                                     time: Date.now.timeIntervalSince(settling.start))
        return settling.from * (1 - CGFloat(done))
    }

    private func neighbour(_ x: CGFloat) -> AppTab? {
        x == 0 ? nil : AppTab(rawValue: tab.rawValue + (x < 0 ? 1 : -1))
    }
}

/// Место экрана: при свайпе — в ряду, иначе скрытые ждут рядом и проявляются с небольшим сдвигом
struct SectionPlace: ViewModifier {
    let page: AppTab
    let calm: Bool
    let sections: Sections

    func body(content: Content) -> some View {
        let step = page.rawValue - sections.tab.rawValue
        let on = step == 0
        content
            .environment(\.tabTap, sections.taps[page, default: 0])
            .opacity(on || (sections.active && abs(step) == 1) ? 1 : 0)
            .offset(x: sections.active ? CGFloat(step) * sections.width + sections.dx
                    : on || calm ? 0 : step < 0 ? -36 : 36)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
            .zIndex(on ? 1 : 0)
    }
}

/// Экран сообщает, что в нём открыта вложенная страница
struct NestedPageKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Места, где движение вбок принадлежит самому элементу: ряд фильтров, график
@MainActor
enum SideSwipeZones {
    static var rects: [AppTab: [UUID: CGRect]] = [:]

    static func contains(_ point: CGPoint, in tab: AppTab) -> Bool {
        rects[tab]?.values.contains { $0.contains(point) } ?? false
    }
}

private struct SideSwipeZone: ViewModifier {
    let tab: AppTab
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                SideSwipeZones.rects[tab, default: [:]][id] = $0
            }
            .onDisappear { SideSwipeZones.rects[tab]?[id] = nil }
    }
}

extension View {
    /// Движение вбок по этому элементу не переключает разделы
    func ownsSideSwipe(in tab: AppTab) -> some View { modifier(SideSwipeZone(tab: tab)) }
}

/// Горизонтальное движение пальца. Прокрутка вниз и вверх остаётся у самих экранов:
/// она ждёт, пока станет ясно, что палец пошёл не вбок
struct SectionPan: UIGestureRecognizerRepresentable {
    let sections: Sections

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(sections: sections) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .began:
            hideKeyboard()
            sections.begin(width: pan.view?.bounds.width ?? 0)
            sections.move(x)
        case .changed:
            sections.move(x)
        case .ended:
            sections.end(translation: x, velocity: pan.velocity(in: pan.view).x)
        case .cancelled, .failed:
            sections.end(translation: 0, velocity: 0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let sections: Sections

        init(sections: Sections) { self.sections = sections }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer,
                  !sections.nested.contains(sections.tab) else { return false }
            let now = pan.location(in: nil), moved = pan.translation(in: nil)
            let start = CGPoint(x: now.x - moved.x, y: now.y - moved.y)
            guard !SideSwipeZones.contains(start, in: sections.tab) else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) * 1.3
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer
        }
    }
}
