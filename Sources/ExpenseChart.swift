import SwiftUI
import UIKit

/// Сумма за месяц и график по дням. Пока палец ведёт по графику, меняется только эта карточка,
/// список внизу перестраивается, когда палец отпустили
struct ExpenseSummary: View {
    let month: Date
    /// Название выбранной категории, пусто — все траты
    let category: String
    /// Траты по дням, с первого числа
    let sums: [Double]
    @Binding var day: Int?

    @State private var scrub: Int?

    private var shown: Int? { scrub ?? day }
    private var total: Double {
        if let shown, sums.indices.contains(shown - 1) { return sums[shown - 1] }
        return sums.reduce(0, +)
    }
    private var label: String {
        let name = category.isEmpty ? "Потрачено" : category
        guard let shown, let date = Calendar.current.date(byAdding: .day, value: shown - 1, to: month.startOfMonth)
        else { return name + " за месяц" }
        return name + ", " + date.dayMonth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(total.rubWhole)
                    .foregroundStyle(total > 0 ? moneyOut : Color.primary)
                    .font(.system(size: 38, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.trailing, 36)
            DayBars(sums: sums, day: $day, scrub: $scrub)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if day != nil {
                Button {
                    withAnimation(.snappy) { day = nil }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(8)
                .accessibilityLabel("Показать весь месяц")
                .transition(.opacity)
            }
        }
        .card(28)
    }
}

/// Столбики по дням. В столбик не надо целиться: выбирается ближайший день с тратами,
/// палец можно вести по графику, на каждом новом дне — отдача
struct DayBars: View {
    let sums: [Double]
    @Binding var day: Int?
    @Binding var scrub: Int?

    @State private var width: CGFloat = 0
    @State private var tick = 0

    private let height: CGFloat = 100

    var body: some View {
        let top = max(sums.max() ?? 0, 1)
        let shown = scrub ?? day
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(sums.indices, id: \.self) { i in
                    Capsule()
                        .fill(color(i, shown: shown))
                        .frame(width: 7, height: sums[i] > 0 ? max(7, height * sums[i] / top) : 3)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: height, alignment: .bottom)
            HStack(spacing: 0) {
                ForEach(sums.indices, id: \.self) { i in
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .overlay {
                            if i % 7 == 0 {
                                Text("\(i + 1)").font(.caption).foregroundStyle(.secondary).fixedSize()
                            }
                        }
                }
            }
            .frame(height: 14)
        }
        .animation(.snappy(duration: 0.2), value: shown)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Нажимается вся область с полями вокруг, а не сами полоски
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { point in
            guard let d = nearest(point.x) else { return }
            tick += 1
            withAnimation(.snappy) { day = d == day ? nil : d }
        }
        .gesture(SidePan(onMove: { x in
            guard let d = nearest(x), d != scrub else { return }
            if d != scrub ?? day { tick += 1 }
            scrub = d
        }, onEnd: { done in
            let last = scrub
            withAnimation(.snappy) {
                if done, let last { day = last }
                scrub = nil
            }
        }))
        .ownsSideSwipe(in: .expenses)
        .padding(.vertical, -10)
        .sensoryFeedback(.selection, trigger: tick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("График по дням")
        .accessibilityValue(shown.map { "\($0) число, \(sums.indices.contains($0 - 1) ? sums[$0 - 1].rubWhole : "")" }
                            ?? "Весь месяц")
        .accessibilityAdjustableAction { direction in
            let days = sums.indices.filter { sums[$0] > 0 }.map { $0 + 1 }
            switch direction {
            case .increment: day = days.first { $0 > day ?? 0 } ?? day
            case .decrement: day = days.last { $0 < day ?? .max } ?? day
            @unknown default: break
            }
        }
    }

    private func color(_ i: Int, shown: Int?) -> Color {
        if shown == i + 1 { return accentBlue }
        if sums[i] <= 0 { return .white.opacity(0.16) }
        return .white.opacity(shown == nil ? 0.55 : 0.22)
    }

    private func nearest(_ x: CGFloat) -> Int? {
        guard width > 0, !sums.isEmpty else { return nil }
        let step = width / CGFloat(sums.count)
        var best: Int?
        var gap = CGFloat.infinity
        for i in sums.indices where sums[i] > 0 {
            let away = abs((CGFloat(i) + 0.5) * step - x)
            if away < gap { (best, gap) = (i + 1, away) }
        }
        return best
    }
}

/// Палец ведёт вбок по элементу. Движение вверх и вниз остаётся прокрутке экрана
private struct SidePan: UIGestureRecognizerRepresentable {
    let onMove: (CGFloat) -> Void
    /// true — палец отпустили, false — движение прервала система
    let onEnd: (Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: onMove(context.converter.localLocation.x)
        case .ended: onEnd(true)
        case .cancelled, .failed: onEnd(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer
        }
    }
}
