import WidgetKit
import SwiftUI

@main
struct PlatezhiWidgets: WidgetBundle {
    var body: some Widget {
        UpcomingWidget()
        MonthWidget()
        CalendarWidget()
        DebtsWidget()
        ExpensesWidget()
        CreditsWidget()
    }
}

// MARK: - Долги

struct DebtsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "debts", provider: SnapProvider()) { e in
            DebtsView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Долги")
        .description("Кто кому должен")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct DebtsView: View {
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
                default: large(s, pal)
                }
            } else {
                EmptyHint(text: "Открой Платежи", pal: pal)
            }
        }
        .widgetURL(DeepLink.debts)
    }

    private func total(_ title: String, _ v: Double, _ c: Color, _ pal: Pal, size: CGFloat = 21) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            Text(v.rubW).font(.system(size: size, weight: .bold)).monospacedDigit()
                .foregroundStyle(c).minimumScaleFactor(0.6).lineLimit(1)
        }
    }

    private func small(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            total("Тебе должны", s.owedMe, pal.pos, pal)
            total("Ты должен", s.iOwe, pal.neg, pal)
            Spacer(minLength: 0)
            HStack(spacing: -7) {
                ForEach(Array(s.people.prefix(4).enumerated()), id: \.offset) { _, p in
                    Avatar(person: p, pal: pal, size: 26)
                        .overlay(Circle().stroke(pal.full ? Color(rgb: pal.theme.bg) : .clear, lineWidth: 2))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ p: WPerson, _ pal: Pal) -> some View {
        HStack(spacing: 10) {
            Avatar(person: p, pal: pal)
            Text(p.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(abs(p.balance).rubW).font(.system(size: 13, weight: .bold)).monospacedDigit()
                    .foregroundStyle(p.balance > 0 ? pal.pos : pal.neg)
                if let d = p.due {
                    Text("до \(d.shortDay)").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(d < Calendar.current.startOfDay(for: entry.date) ? pal.red : pal.sub)
                }
            }
        }
    }

    private func buttons(_ pal: Pal, wide: Bool) -> some View {
        HStack(spacing: wide ? 8 : 6) {
            Link(destination: DeepLink.give) { Pill(title: "Дать", symbol: "arrow.up", pal: pal, wide: wide) }
            Link(destination: DeepLink.take) { Pill(title: "Взять", symbol: "arrow.down", pal: pal, wide: wide) }
        }
    }

    private func medium(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(spacing: 6) {
            HStack {
                HStack(spacing: 14) {
                    Text("+\(s.owedMe.rubW)").foregroundStyle(pal.pos)
                    Text("−\(s.iOwe.rubW)").foregroundStyle(pal.neg)
                }
                .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                Spacer()
                buttons(pal, wide: false)
            }
            if s.people.isEmpty {
                EmptyHint(text: "Долгов нет", pal: pal)
            } else {
                ForEach(Array(s.people.prefix(3).enumerated()), id: \.offset) { _, p in row(p, pal).frame(height: 34) }
                Spacer(minLength: 0)
            }
        }
    }

    private func large(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                total("Тебе должны", s.owedMe, pal.pos, pal, size: 19)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pal.glass))
                total("Ты должен", s.iOwe, pal.neg, pal, size: 19)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pal.glass))
            }
            .padding(.bottom, 6)
            if s.people.isEmpty {
                EmptyHint(text: "Долгов нет", pal: pal)
            } else {
                ForEach(Array(s.people.prefix(5).enumerated()), id: \.offset) { _, p in row(p, pal).frame(height: 40) }
                Spacer(minLength: 0)
            }
            buttons(pal, wide: true)
        }
    }
}

// MARK: - Расходы

struct ExpensesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "expenses", provider: SnapProvider()) { e in
            ExpensesView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Расходы")
        .description("Траты месяца и быстрый ввод")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}

struct ExpensesView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let pal = Pal(entry.snap, mode)
        Group {
            if let s = entry.snap {
                switch family {
                case .systemSmall: small(s, pal).widgetURL(DeepLink.newExpense())
                case .systemMedium: medium(s, pal).widgetURL(DeepLink.expenses)
                case .accessoryCircular: circular.widgetURL(DeepLink.newExpense())
                default: large(s, pal).widgetURL(DeepLink.expenses)
                }
            } else {
                EmptyHint(text: "Открой Платежи", pal: pal)
            }
        }
    }

    /// Суммы текущего месяца; если месяц сменился без открытия приложения, показываем ноль
    private func month(_ s: WidgetSnapshot) -> Double { s.isCurrent(entry.date) ? s.expMonth : 0 }
    private func today(_ s: WidgetSnapshot) -> Double { s.expenses(on: entry.date) }

    private func small(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Сегодня").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            Text(today(s).rubW).font(.system(size: 21, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text("\(entry.date.monthName.lowercased()) \(month(s).rubW)")
                .font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(pal.sub)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 4)
            Spacer(minLength: 0)
            Pill(title: "Расход", symbol: "plus", pal: pal, prominent: true, wide: true)
        }
    }

    private func catTile(_ c: WCategory, _ pal: Pal, compact: Bool) -> some View {
        Link(destination: DeepLink.newExpense(c.raw)) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: c.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(pal.full ? Color(rgb: c.color) : pal.fg)
                    .shadow(color: pal.full ? Color(rgb: c.color).opacity(0.55) : .clear, radius: 3)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(pal.full ? Color.white.opacity(0.1) : .white.opacity(0.16)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white.opacity(pal.full ? 0.16 : 0), lineWidth: 0.8))
                Spacer(minLength: 4)
                Text(c.title).font(.system(size: compact ? 11 : 12, weight: .semibold)).foregroundStyle(pal.fg)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(compact ? 8 : 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pal.glass))
        }
    }

    private func medium(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.date.monthName).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                Text(month(s).rubW).font(.system(size: 24, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                    .minimumScaleFactor(0.6).lineLimit(1)
                    .padding(.top, 2)
                Text("сегодня \(today(s).rubW)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(pal.sub).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.top, 2)
                Spacer(minLength: 0)
                Link(destination: DeepLink.newExpense()) {
                    Pill(title: "Расход", symbol: "plus", pal: pal, prominent: true, wide: true)
                }
            }
            .frame(width: 118)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    ForEach(Array(s.quick.prefix(2).enumerated()), id: \.offset) { _, c in catTile(c, pal, compact: false) }
                }
                GridRow {
                    ForEach(Array(s.quick.dropFirst(2).prefix(2).enumerated()), id: \.offset) { _, c in catTile(c, pal, compact: false) }
                }
            }
        }
    }

    private func large(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        let split = s.isCurrent(entry.date) ? s.expSplit : []
        let total = split.reduce(0) { $0 + $1.sum }
        let tones: [Double] = [1, 0.75, 0.55, 0.38, 0.24]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.date.monthName).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                    Text(month(s).rubW).font(.system(size: 26, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                    Text("сегодня \(today(s).rubW)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(pal.sub)
                }
                Spacer()
                Link(destination: DeepLink.newExpense()) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(pal.onAccent)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(pal.accent))
                        .widgetAccentable()
                }
                .accessibilityLabel("Новый расход")
            }
            if total > 0 {
                GeometryReader { g in
                    HStack(spacing: 2) {
                        ForEach(Array(split.enumerated()), id: \.offset) { i, c in
                            Rectangle()
                                .fill(pal.full ? Color(rgb: c.color) : .white.opacity(tones[min(i, 4)]))
                                .frame(width: max(2, (g.size.width - CGFloat(split.count - 1) * 2) * CGFloat(c.sum / total)))
                        }
                    }
                }
                .frame(height: 8)
                .clipShape(Capsule())
                .padding(.top, 14).padding(.bottom, 6)
                ForEach(Array(split.enumerated()), id: \.offset) { i, c in
                    HStack(spacing: 8) {
                        Circle().fill(pal.full ? Color(rgb: c.color) : .white.opacity(tones[min(i, 4)])).frame(width: 8, height: 8)
                        Text(c.title).font(.system(size: 12, weight: .medium)).foregroundStyle(pal.fg)
                        Spacer()
                        Text(c.sum.rubW).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(pal.fg)
                    }
                    .frame(height: 22)
                }
            } else {
                EmptyHint(text: "Трат в этом месяце нет", pal: pal)
            }
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                ForEach(Array(s.quick.prefix(4).enumerated()), id: \.offset) { _, c in catTile(c, pal, compact: true) }
            }
            .frame(height: 64)
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "plus").font(.system(size: 18, weight: .bold))
                Text("расход").font(.system(size: 9, weight: .semibold))
            }
        }
    }
}

// MARK: - Кредиты

struct CreditsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "credits", provider: SnapProvider()) { e in
            CreditsView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Кредиты")
        .description("Остаток долга по кредитам")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct CreditsView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let pal = Pal(entry.snap, mode)
        Group {
            if let s = entry.snap {
                if s.credits.isEmpty {
                    EmptyHint(text: "Кредитов нет", pal: pal)
                } else {
                    switch family {
                    case .systemSmall: small(s, pal)
                    case .systemMedium: medium(s, pal)
                    default: large(s, pal)
                    }
                }
            } else {
                EmptyHint(text: "Открой Платежи", pal: pal)
            }
        }
        .widgetURL(DeepLink.credits)
    }

    private func left(_ s: WidgetSnapshot) -> Double { s.credits.reduce(0) { $0 + $1.balance } }

    /// Доля выплаченного по числу платежей, взвешенная суммой платежа
    private func ratio(_ list: [WCredit]) -> Double {
        let total = list.reduce(0) { $0 + Double($1.totalCount) * $1.monthly }
        let paid = list.reduce(0) { $0 + Double($1.paidCount) * $1.monthly }
        return total > 0 ? paid / total : 0
    }

    private func small(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Осталось").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            Text(left(s).rubW).font(.system(size: 21, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                .minimumScaleFactor(0.5).lineLimit(1)
            Spacer(minLength: 0)
            Bar(ratio: ratio(s.credits), pal: pal, height: 6)
            Text("\(Int((ratio(s.credits) * 100).rounded()))% выплачено")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                .padding(.top, 7)
        }
    }

    private func medium(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(s.credits.prefix(3).enumerated()), id: \.offset) { i, c in
                if i > 0 { Spacer(minLength: 0) }
                VStack(spacing: 7) {
                    HStack(spacing: 10) {
                        BadgeView(badge: c.badge, pal: pal, size: 22)
                        Text(c.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
                        Spacer()
                        Text(c.balance.rubW).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                    }
                    Bar(ratio: ratio([c]), pal: pal, height: 4)
                }
            }
            if s.credits.count < 3 { Spacer(minLength: 0) }
        }
    }

    private func large(_ s: WidgetSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Осталось по кредитам").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            Text(left(s).rubW).font(.system(size: 26, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
            Bar(ratio: ratio(s.credits), pal: pal, height: 6).padding(.top, 10)
            Spacer(minLength: 0)
            ForEach(Array(s.credits.prefix(4).enumerated()), id: \.offset) { _, c in
                Rectangle().fill(pal.track).frame(height: 0.5)
                VStack(spacing: 9) {
                    HStack(spacing: 10) {
                        BadgeView(badge: c.badge, pal: pal)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
                            if let end = c.end {
                                Text("до \(end.monthYear)").font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(c.balance.rubW).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                            Text("\(c.monthly.rubW) в мес").font(.system(size: 11, weight: .medium)).monospacedDigit()
                                .foregroundStyle(pal.sub)
                        }
                    }
                    Bar(ratio: ratio([c]), pal: pal, height: 4)
                }
                .padding(.vertical, 11)
            }
        }
    }
}

extension Date {
    /// «марта 2041» для «до марта 2041»
    var monthYear: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: self)
    }
}
