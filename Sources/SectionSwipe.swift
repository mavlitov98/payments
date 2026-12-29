import SwiftUI
import UIKit

/// Перелистывание разделов пальцем. Живёт отдельно от RootView: пока палец движется,
/// меняется только место экранов, сами они не перерисовываются
@MainActor
@Observable
final class SectionSwipe {
    /// Экраны стоят в ряд: палец на экране или ряд ещё доезжает
    var active = false
    var dx: CGFloat = 0
    var width: CGFloat = 0
    /// Разделы, где открыта вложенная страница: там свайп вправо — это «назад»
    @ObservationIgnored var nested: Set<AppTab> = []
    /// Номер движения: конец прошлого не должен сбросить начатое новое
    @ObservationIgnored private var run = 0

    func begin(width: CGFloat) {
        run += 1
        self.width = width
        dx = 0
        active = true
    }

    /// За крайними разделами экран идёт за пальцем туго
    func move(_ x: CGFloat, from tab: AppTab) {
        dx = neighbour(of: tab, x) == nil ? x * 0.22 : x
    }

    func end(velocity: CGFloat, tab: AppTab, open: (AppTab) -> Void) {
        let target = neighbour(of: tab, dx)
        let sameWay = velocity * dx > 0
        let far = abs(dx) > width * 0.4 && (sameWay || abs(velocity) < 300)
        let fast = sameWay && abs(velocity) > 350
        let mine = run
        withAnimation(.spring(duration: 0.36, bounce: 0)) {
            if let target, far || fast { open(target) }
            dx = 0
        } completion: {
            if self.run == mine { self.active = false }
        }
    }

    /// Раздел открыли нажатием: обычный переход
    func stop() {
        run += 1
        active = false
        dx = 0
    }

    private func neighbour(of tab: AppTab, _ x: CGFloat) -> AppTab? {
        x == 0 ? nil : AppTab(rawValue: tab.rawValue + (x < 0 ? 1 : -1))
    }
}

/// Место экрана: при свайпе — в ряду, иначе скрытые ждут рядом и проявляются с небольшим сдвигом
struct SectionPlace: ViewModifier {
    let page: AppTab
    let tab: AppTab
    let calm: Bool
    let swipe: SectionSwipe

    func body(content: Content) -> some View {
        let step = page.rawValue - tab.rawValue
        let on = step == 0
        content
            .opacity(on || (swipe.active && abs(step) == 1) ? 1 : 0)
            .offset(x: swipe.active ? CGFloat(step) * swipe.width + swipe.dx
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

/// Горизонтальное движение пальца. Прокрутка вниз и вверх остаётся у самих экранов:
/// она ждёт, пока станет ясно, что палец пошёл не вбок
struct SectionPan: UIGestureRecognizerRepresentable {
    let swipe: SectionSwipe
    let tab: AppTab
    let open: (AppTab) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(swipe: swipe, tab: tab) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.tab = tab
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .began:
            hideKeyboard()
            swipe.begin(width: pan.view?.bounds.width ?? 0)
            swipe.move(x, from: tab)
        case .changed:
            swipe.move(x, from: tab)
        case .ended:
            swipe.end(velocity: pan.velocity(in: pan.view).x, tab: tab, open: open)
        case .cancelled, .failed:
            swipe.end(velocity: 0, tab: tab, open: { _ in })
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let swipe: SectionSwipe
        var tab: AppTab

        init(swipe: SectionSwipe, tab: AppTab) {
            self.swipe = swipe
            self.tab = tab
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, !swipe.nested.contains(tab) else { return false }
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
