import WidgetKit
import SwiftUI

// MARK: - Предстоящие

struct UpcomingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "upcoming", provider: SnapProvider()) { e in
            UpcomingView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Предстоящие")
        .description("Ближайшие платежи с отметкой об оплате")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct UpcomingView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let pal = Pal(entry.snap, mode)
        Group {
            if let s = entry.snap {
                switch family {
                case .systemSmall: small(s, pal)
                case .systemMedium: medium(s, pal)
                case .accessoryRectangular: rect(s)
                case .accessoryInline: inline(s)
                default: large(s, pal)
                }
            } else {
                EmptyHint(text: "Открой Платежи", pal: pal)
            }
        }
        .widgetURL(DeepLink.payments)
    }

    @ViewBuilder
    private func small(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        if let p = s.unpaid.first {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BadgeView(badge: p.badge, pal: pal)
                    Spacer()
                    Text(whenText(p, now: entry.date))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(whenColor(p, now: entry.date, pal))
                }
                Spacer(minLength: 0)
                Text(p.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.sub).lineLimit(1)
                HStack(alignment: .bottom) {
                    Text(p.amount.rubW)
                        .font(.system(size: 21, weight: .bold)).monospacedDigit()
                        .foregroundStyle(pal.fg)
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Spacer(minLength: 4)
                    CheckButton(id: p.id, pal: pal, big: true)
                }
                .padding(.top, 2)
            }
        } else {
            DoneView(text: "Всё оплачено", pal: pal)
        }
    }

    @ViewBuilder
    private func medium(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        let list = Array(s.unpaid.prefix(3))
        if list.isEmpty {
            DoneView(text: "Всё оплачено", pal: pal)
        } else {
            VStack(spacing: 4) {
                ForEach(list) { p in PaymentRow(p: p, now: entry.date, pal: pal) }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func large(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        let base = UpcomingMonths.base(s, now: entry.date)
        let chosen = UpcomingMonths.shown(base: base)
        let baseItems = UpcomingMonths.items(s, base, base: base)
        // Текущий месяц оплачен и стрелками не листали: сразу следующий
        let autoNext = chosen == base && !baseItems.isEmpty && !baseItems.contains { !$0.paid }
        let shown = autoNext ? WPeriod.add(base, 1) : chosen
        let items = shown == base ? baseItems : UpcomingMonths.items(s, shown, base: base)
        let groups = LargeGroups.make(items, limit: autoNext ? 5 : 6)
        let left = items.filter { !$0.paid }.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(WPeriod.start(shown).monthName).font(.system(size: 15, weight: .bold)).foregroundStyle(pal.fg)
                if left > 0 {
                    Text(left.rubW).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(pal.sub)
                }
                Spacer()
                MonthArrow(symbol: "chevron.left", delta: -1, enabled: shown > base && !autoNext, pal: pal)
                MonthArrow(symbol: "chevron.right", delta: autoNext ? 2 : 1,
                           enabled: shown < WPeriod.add(base, UpcomingMonths.maxAhead), pal: pal)
            }
            if autoNext {
                Label("\(WPeriod.start(base).monthName) оплачен", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(pal.full ? Color(rgb: 0x5BE07F) : pal.sub)
                    .padding(.top, 4)
            }
            if groups.isEmpty {
                DoneView(text: items.isEmpty ? "Платежей нет" : "Всё оплачено", pal: pal)
            } else {
                ForEach(groups, id: \.title) { g in
                    HStack(alignment: .firstTextBaseline) {
                        Text(g.title).font(.system(size: 12, weight: .bold))
                            .foregroundStyle(g.title == "Просрочено" ? pal.red : pal.fg)
                        Spacer()
                        Text(g.left.rubW).font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(pal.sub)
                    }
                    .padding(.top, 10)
                    Bar(ratio: g.ratio, pal: pal, height: 3).padding(.top, 5).padding(.bottom, 2)
                    ForEach(g.items) { p in PaymentRow(p: p, now: entry.date, pal: pal) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func rect(_ s: WidgetSnapshot) -> some View {
        if let p = s.unpaid.first {
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                Text(p.amount.rubW).font(.system(size: 17, weight: .bold)).monospacedDigit()
                Text(whenText(p, now: entry.date)).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Label("Всё оплачено", systemImage: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
        }
    }

    @ViewBuilder
    private func inline(_ s: WidgetSnapshot) -> some View {
        if let p = s.unpaid.first {
            Label("\(p.title) \(whenText(p, now: entry.date)), \(p.amount.rubW)", systemImage: "creditcard")
        } else {
            Label("Всё оплачено", systemImage: "checkmark.circle")
        }
    }
}

/// Группы для большого виджета, как в приложении: по доходам
struct LargeGroups {
    let title: String
    let items: [WPayment]
    let left: Double
    let ratio: Double

    static func make(_ all: [WPayment], limit: Int) -> [LargeGroups] {
        var order: [String] = []
        for p in all.sorted(by: { ($0.overdue ? 0 : 1, $0.date) < ($1.overdue ? 0 : 1, $1.date) })
            where !order.contains(p.group) { order.append(p.group) }
        var budget = limit
        var out: [LargeGroups] = []
        for title in order {
            let items = all.filter { $0.group == title }
            let open = items.filter { !$0.paid }.sorted { $0.date < $1.date }
            guard !open.isEmpty, budget > 0 else { continue }
            let total = items.reduce(0) { $0 + $1.amount }
            let left = open.reduce(0) { $0 + $1.amount }
            out.append(LargeGroups(title: title, items: Array(open.prefix(budget)), left: left,
                                   ratio: total > 0 ? (total - left) / total : 0))
            budget -= min(budget, open.count)
            // заголовок группы занимает место почти как строка
            if budget > 0 && out.count > 1 { budget -= 1 }
        }
        return out
    }
}

// MARK: - Месяц

struct MonthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "month", provider: SnapProvider()) { e in
            MonthView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Месяц")
        .description("Сколько осталось заплатить в этом месяце")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}

struct MonthView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let pal = Pal(entry.snap, mode)
        Group {
            if let s = entry.snap {
                switch family {
                case .systemSmall: small(s, pal)
                case .systemMedium: VStack(alignment: .leading, spacing: 0) { summary(s, pal, spaced: true) }
                case .accessoryCircular: circular(s)
                default: large(s, pal)
                }
            } else {
                EmptyHint(text: "Открой Платежи", pal: pal)
            }
        }
        .widgetURL(DeepLink.payments)
    }

    private func small(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        ZStack {
            Circle().stroke(pal.track, lineWidth: 9)
            Circle().trim(from: 0, to: s.monthRatio)
                .stroke(pal.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: 1) {
                Text("осталось").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                Text(s.monthLeft.rubW)
                    .font(.system(size: 17, weight: .bold)).monospacedDigit()
                    .foregroundStyle(pal.fg)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
            .padding(.horizontal, 14)
        }
        .padding(6)
    }

    @ViewBuilder
    private func summary(_ s: WidgetSnapshot, _ pal: Pal, spaced: Bool) -> some View {
        let items = s.monthItems
        Text("Осталось заплатить").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
        Text(s.monthLeft.rubW)
            .font(.system(size: 30, weight: .bold)).monospacedDigit()
            .foregroundStyle(pal.fg)
            .padding(.top, 2)
        if spaced { Spacer(minLength: 0) }
        Bar(ratio: s.monthRatio, pal: pal, height: 6).padding(.top, spaced ? 0 : 12)
        HStack {
            Text("оплачено \(s.monthPaid.rubW)")
            Spacer()
            Text("\(items.filter(\.paid).count) из \(items.count)")
        }
        .font(.system(size: 12, weight: .semibold)).monospacedDigit()
        .foregroundStyle(pal.sub)
        .padding(.top, 8)
    }

    private func large(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            summary(s, pal, spaced: false)
            Spacer(minLength: 0)
            ForEach(Array(s.incomes.enumerated()), id: \.offset) { _, i in
                Rectangle().fill(pal.track).frame(height: 0.5)
                HStack(spacing: 12) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(pal.full ? Color(rgb: 0x5BE07F) : pal.fg)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(pal.full ? Color(rgb: 0x5BE07F).opacity(0.18) : .white.opacity(0.16)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg)
                        Text(i.date.longDay).font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(abs(i.free).rubW).font(.system(size: 13, weight: .bold)).monospacedDigit()
                            .foregroundStyle(i.free < 0 ? pal.red : pal.fg)
                        Text(i.free < 0 ? "не хватает" : "свободно")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub)
                    }
                }
                .padding(.vertical, 12)
            }
        }
    }

    private func circular(_ s: WidgetSnapshot) -> some View {
        let open = s.monthItems.filter { !$0.paid }.count
        return Gauge(value: s.monthRatio) {
            Text("платежи")
        } currentValueLabel: {
            Text("\(open)").monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }
}

// MARK: - Календарь

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "calendar", provider: SnapProvider()) { e in
            CalendarView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Календарь")
        .description("Дни платежей на неделю и месяц")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct CalendarView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    private let cal = Calendar.current
    private static let wd = ["вс", "пн", "вт", "ср", "чт", "пт", "сб"]

    var body: some View {
        let pal = Pal(entry.snap, mode)
        Group {
            if let s = entry.snap {
                switch family {
                case .systemSmall: small(s, pal)
                case .systemMedium: medium(s, pal)
                default: large(s, pal)
                }
            } else {
                EmptyHint(text: "Открой Платежи", pal: pal)
            }
        }
        .widgetURL(DeepLink.payments)
    }

    private var week: [Date] {
        let today = cal.startOfDay(for: entry.date)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    /// nil — нет платежей, true — есть неоплаченные, false — всё оплачено
    private func state(_ s: WidgetSnapshot, _ d: Date) -> Bool? {
        let list = s.payments.filter { !$0.overdue && cal.isDate($0.date, inSameDayAs: d) }
        if list.isEmpty { return nil }
        return list.contains { !$0.paid }
    }

    private func dot(_ st: Bool?, _ pal: Pal, size: CGFloat = 5) -> some View {
        Circle()
            .fill(st == true ? pal.accent : st == false ? (pal.full ? Color(rgb: 0x5BE07F).opacity(0.8) : .white.opacity(0.35)) : .clear)
            .frame(width: size, height: size)
            .widgetAccentable(st == true)
    }

    private func weekSum(_ s: WidgetSnapshot) -> Double {
        guard let end = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: entry.date)) else { return 0 }
        return s.payments.filter { !$0.paid && !$0.overdue && $0.date < end && $0.date >= cal.startOfDay(for: entry.date) }
            .reduce(0) { $0 + $1.amount }
    }

    private func label(_ d: Date, _ i: Int) -> String { i == 0 ? "сег" : Self.wd[cal.component(.weekday, from: d) - 1] }

    private func small(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("7 дней").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            Text(weekSum(s).rubW).font(.system(size: 21, weight: .bold)).monospacedDigit()
                .foregroundStyle(pal.fg).minimumScaleFactor(0.6).lineLimit(1)
                .padding(.top, 2)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 5) {
                        Text(label(d, i)).font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(i == 0 ? pal.accent : pal.sub)
                        dot(state(s, d), pal, size: 6)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func medium(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Неделя").font(.system(size: 15, weight: .bold)).foregroundStyle(pal.fg)
                Spacer()
                Text(weekSum(s).rubW).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(pal.sub)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(Array(week.enumerated()), id: \.offset) { i, d in
                    let st = state(s, d)
                    VStack(spacing: 5) {
                        Text(label(d, i)).font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(i == 0 ? pal.accent : pal.sub)
                        Text("\(cal.component(.day, from: d))").font(.system(size: 17, weight: .bold)).monospacedDigit()
                            .foregroundStyle(pal.fg)
                        dot(st, pal, size: 6)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(st == true ? pal.glass : .clear))
                }
            }
        }
    }

    private func large(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        let start = entry.date.startOfMonthW
        let days = cal.range(of: .day, in: .month, for: start)?.count ?? 30
        let lead = (cal.component(.weekday, from: start) + 5) % 7
        let cells: [Date?] = Array(repeating: nil, count: lead)
            + (0..<days).map { cal.date(byAdding: .day, value: $0, to: start) }
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let today = cal.startOfDay(for: entry.date)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date.monthName).font(.system(size: 15, weight: .bold)).foregroundStyle(pal.fg)
                Spacer()
                Text("осталось \(s.monthLeft.rubW)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(pal.sub)
            }
            .padding(.bottom, 10)
            HStack(spacing: 0) {
                ForEach(["пн", "вт", "ср", "чт", "пт", "сб", "вс"], id: \.self) { w in
                    Text(w).font(.system(size: 10, weight: .semibold)).foregroundStyle(pal.sub).frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 2) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            let d = i < row.count ? row[i] : nil
                            VStack(spacing: 3) {
                                if let d {
                                    let isToday = cal.isDate(d, inSameDayAs: today)
                                    Text("\(cal.component(.day, from: d))")
                                        .font(.system(size: 12, weight: isToday ? .bold : .medium)).monospacedDigit()
                                        .foregroundStyle(isToday ? pal.onAccent : pal.fg)
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(isToday ? pal.accent : .clear))
                                        .widgetAccentable(isToday)
                                        .opacity(d < today ? 0.45 : 1)
                                    dot(state(s, d), pal)
                                } else {
                                    Color.clear.frame(width: 24, height: 24)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 34)
                }
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
            Rectangle().fill(pal.track).frame(height: 0.5).padding(.bottom, 8)
            if let p = s.unpaid.first {
                HStack(spacing: 10) {
                    BadgeView(badge: p.badge, pal: pal)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
                        Text(whenText(p, now: entry.date)).font(.system(size: 11, weight: .medium))
                            .foregroundStyle(whenColor(p, now: entry.date, pal))
                    }
                    Spacer()
                    Text(p.amount.rubW).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                    CheckButton(id: p.id, pal: pal)
                }
            } else {
                Text("Всё оплачено").font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg)
            }
        }
    }
}

/// Круглая стрелка листания месяцев
struct MonthArrow: View {
    let symbol: String
    let delta: Int
    let enabled: Bool
    let pal: Pal

    var body: some View {
        Button(intent: ShiftMonthIntent(delta: delta)) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(pal.fg)
                .frame(width: 30, height: 30)
                .background(Circle().fill(pal.glass))
                .opacity(enabled ? 1 : 0.3)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(delta < 0 ? "Предыдущий месяц" : "Следующий месяц")
    }
}

extension Date {
    var startOfMonthW: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self)) ?? self
    }
}
