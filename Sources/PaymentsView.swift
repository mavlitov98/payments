import SwiftUI
import SwiftData

/// Что показывать в «Платежах»
enum PaymentFilter: CaseIterable {
    case all, credits, subscriptions
    var title: String {
        switch self {
        case .all: "Все"
        case .credits: "Кредиты"
        case .subscriptions: "Подписки"
        }
    }
}

struct PaymentsView: View {
    @Environment(\.tabTap) private var tabTap
    @Environment(\.modelContext) private var ctx
    @Environment(\.addNew) private var addNew
    @Query(sort: \Payment.dueDate) private var payments: [Payment]
    @Query private var records: [PaymentRecord]
    @Query(sort: \Income.day) private var incomes: [Income]
    @AppStorage("balanceLoad") private var balance = true
    @Binding var month: Date
    @Binding var filter: PaymentFilter
    @State private var path = NavigationPath()
    @State private var editing: Payment?
    @State private var showIncomes = false
    /// Раскрытые блоки «Наперёд за …» и «За …» (id группы); по умолчанию все свёрнуты
    @State private var openAhead: Set<String> = []
    /// Группы, где раскрыты разовые доходы
    @State private var openExtras: Set<String> = []
    @State private var editingIncome: Income?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if filter == .all {
                        ScreenHeader(subtitle: month.monthTitle, title: "Платежи", month: $month)
                    } else {
                        ScreenHeader(subtitle: Date.now.monthTitle, title: "Платежи")
                    }
                    FilterChips(selection: $filter, options: PaymentFilter.allCases.map { (value: $0, title: $0.title) })
                    // Фильтры сменяют друг друга на одном месте, поэтому лежат в ZStack
                    ZStack(alignment: .topLeading) {
                        switch filter {
                        case .all: monthContent.transition(.opacity)
                        case .credits: CreditsContent().transition(.opacity)
                        case .subscriptions: SubscriptionsContent { editing = $0 }.transition(.opacity)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, dockSpace)
                .animation(.snappy, value: records.count)
            }
            .rootScroll()
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Payment.self) { CreditDetailView(payment: $0) }
        }
        .preference(key: NestedPageKey.self, value: !path.isEmpty)
        .onChange(of: tabTap) { path = NavigationPath() }
        .sheet(item: $editing) { p in
            PaymentEditor(payment: p, suggestedMonth: month)
        }
        .sheet(isPresented: $showIncomes) {
            IncomesEditor()
        }
        .sheet(item: $editingIncome) { IncomeEditor(income: $0) }
    }

    /// Все платежи месяца по доходам
    private var monthContent: some View {
        let ledger = Ledger(payments: payments, records: records)
        let period = Period.of(month)
        let monthItems = ledger.occurrences(in: period)
        let overdue = period == Period.current ? ledger.overdue(before: period) : []
        let upcoming = overdue + monthItems.filter { !$0.isPaid }
        let paid = monthItems.filter(\.isPaid)
        let total = (monthItems + overdue).reduce(0) { $0 + $1.amount }
        let paidSum = paid.reduce(0) { $0 + $1.amount }
        let alloc = incomes.regular.isEmpty ? Allocation.empty
            : Allocator.compute(ledger: ledger, incomes: incomes, period: period, balance: balance)
        let nextItems = ledger.occurrences(in: Period.add(period, 1))
        let previousItems = ledger.occurrences(in: Period.add(period, -1))
        let groups = IncomeGroup.make(monthItems, ahead: nextItems, behind: previousItems, alloc, period: period)

        return VStack(alignment: .leading, spacing: 22) {
            if upcoming.isEmpty && paid.isEmpty && groups.isEmpty {
                EmptyScreen(icon: Image("EmptyPayments"),
                            title: "В \(month.monthPrepositional) платить нечего",
                            text: "Добавь аренду или подписку, и я напомню вовремя",
                            button: "Добавить платёж", reserved: 216) { addNew() }
            } else {
                SummaryCard(left: total - paidSum, paid: paidSum, total: total,
                            overdueCount: upcoming.filter { $0.date.daysFromToday < 0 }.count)
                if incomes.regular.isEmpty {
                    IncomePromptCard { showIncomes = true }
                }
            }

            if incomes.regular.isEmpty {
                if !upcoming.isEmpty {
                    GlassSection(title: "Предстоящие") { rows(upcoming, alloc) }
                }
                if !paid.isEmpty {
                    GlassSection(title: "Оплачено") { rows(paid, alloc) }
                }
            } else {
                if !overdue.isEmpty {
                    GlassSection(title: "Просрочено",
                                 trailing: overdue.reduce(0) { $0 + $1.amount }.rubWhole,
                                 trailingColor: .primary, trailingFont: .title3.weight(.semibold),
                                 note: "оплатить сейчас", noteColor: overdueRed) { rows(overdue, alloc) }
                }
                ForEach(groups) { g in
                    GlassSection(title: g.title, note: g.slot == nil ? "нет дохода до срока" : "",
                                 shares: g.shares, done: g.done) {
                        if let slot = g.slot, !slot.extras.isEmpty {
                            extrasBlock(g.id, slot.extras)
                            if !g.items.isEmpty { RowDivider() }
                        }
                        rows(g.items, alloc)
                        if !g.ahead.isEmpty {
                            if !g.items.isEmpty || g.slot?.extras.isEmpty == false { RowDivider() }
                            otherMonthBlock("Наперёд за", g.ahead, key: g.id)
                        }
                        if !g.behind.isEmpty {
                            if !g.items.isEmpty || !g.ahead.isEmpty || g.slot?.extras.isEmpty == false { RowDivider() }
                            otherMonthBlock("За", g.behind, key: g.id + "-behind")
                        }
                    }
                }
            }
        }
    }

    /// Разовые доходы группы: один — строкой, несколько — свёрнуты в одну строку
    @ViewBuilder
    private func extrasBlock(_ id: String, _ extras: [Income]) -> some View {
        if extras.count == 1, let one = extras.first {
            Button { editingIncome = one } label: { extraRow(one, arrow: false) }
                .buttonStyle(.plain)
        } else {
            let open = openExtras.contains(id)
            let sum = extras.reduce(0) { $0 + $1.amount }
            Button {
                withAnimation(.snappy) {
                    if open { openExtras.remove(id) } else { openExtras.insert(id) }
                }
            } label: {
                extraLine("\(extras.count) разовых", Self.span(extras), sum) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .frame(width: 20)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Свернуть" : "Показать доходы")
            if open {
                ForEach(extras) { income in
                    RowDivider()
                    Button { editingIncome = income } label: { extraRow(income, arrow: true) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func extraRow(_ income: Income, arrow: Bool) -> some View {
        extraLine(income.name, (income.onceDate ?? .now).dayMonth, income.amount) {
            // Суммы стоят ровно под общей, у которой справа стрелка
            if arrow { Color.clear.frame(width: 20, height: 1) }
        }
    }

    private func extraLine<Tail: View>(_ title: String, _ dates: String, _ sum: Double,
                                       @ViewBuilder tail: () -> Tail) -> some View {
        HStack(spacing: 6) {
            Text(title).lineLimit(1)
            Text(dates).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 8)
            Text("+\(sum.rubWhole)")
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(tookColor)
                .fixedSize()
            tail()
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    /// «15–17 января», «28 января – 3 февраля»
    private static func span(_ extras: [Income]) -> String {
        let dates = extras.compactMap(\.onceDate)
        guard let a = dates.min(), let b = dates.max() else { return "" }
        let cal = Calendar.current
        if cal.isDate(a, inSameDayAs: b) { return a.dayMonth }
        return Period.of(a) == Period.of(b) ? "\(cal.component(.day, from: a))–\(b.dayMonth)"
            : "\(a.dayMonth) – \(b.dayMonth)"
    }

    /// Платежи соседнего месяца из этого же дохода, свёрнуты в одну строку
    @ViewBuilder
    private func otherMonthBlock(_ prefix: String, _ items: [Occurrence], key: String) -> some View {
        let open = openAhead.contains(key)
        let sum = items.reduce(0) { $0 + $1.amount }
        let left = items.filter { !$0.isPaid }
        let first = items.first!.date, last = items.last!.date
        let dates = Calendar.current.isDate(first, inSameDayAs: last) ? first.dayMonth
            : "с \(Calendar.current.component(.day, from: first)) по \(last.dayMonth)"
        let monthNominative = Period.monthStart(Period.of(first)).monthTitle
            .components(separatedBy: " ").first?.lowercased() ?? ""
        Button {
            withAnimation(.snappy) {
                if open { openAhead.remove(key) } else { openAhead.insert(key) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: left.isEmpty ? "checkmark.circle.fill" : "calendar")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accentBlue)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accentBlue.opacity(0.2)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(prefix) \(monthNominative)").font(.body.weight(.semibold))
                    Text(left.isEmpty ? (items.count == 1 ? "оплачен" : "все оплачены")
                         : "\(items.count) \(ruPayments(items.count)) \(dates)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(sum.rubWhole)
                    .font(.body.weight(.bold))
                    .foregroundStyle(left.isEmpty ? Color.secondary : moneyOut)
                    .monospacedDigit()
                    .fixedSize()
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .frame(width: 40)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(prefix) \(monthNominative), \(sum.rubWhole)")
        .accessibilityHint(open ? "Свернуть" : "Показать платежи")
        if open {
            VStack(spacing: 0) {
                RowDivider()
                rows(items, alloc: nil)
            }
            .background(accentBlue.opacity(0.06))
        }
    }

    @ViewBuilder
    private func rows(_ items: [Occurrence], _ alloc: Allocation) -> some View {
        rows(items, alloc: alloc)
    }

    @ViewBuilder
    private func rows(_ items: [Occurrence], alloc: Allocation?) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, o in
            if index > 0 { RowDivider() }
            PaymentRow(occurrence: o, early: alloc?.isEarly(o) ?? false) {
                withAnimation(.snappy) { PaymentActions.togglePaid(o, in: ctx) }
            }
            .contentShape(Rectangle())
            .onTapGesture { editing = o.payment }
            .contextMenu {
                Button {
                    withAnimation { PaymentActions.togglePaid(o, in: ctx) }
                } label: {
                    Label(o.isPaid ? "Снять отметку" : "Оплачено",
                          systemImage: o.isPaid ? "arrow.uturn.backward" : "checkmark.circle")
                }
                Button { editing = o.payment } label: { Label("Изменить", systemImage: "pencil") }
                Button(role: .destructive) {
                    withAnimation { PaymentActions.delete(o.payment, in: ctx) }
                } label: {
                    Label("Удалить платёж", systemImage: "trash")
                }
            }
        }
    }
}

struct SummaryCard: View {
    let left: Double
    let paid: Double
    let total: Double
    let overdueCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Осталось оплатить")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(left.rub)
                    .foregroundStyle(left > 0 ? moneyOut : Color.primary)
                    .font(.system(size: 38, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(accentBlue)
                        .frame(width: total > 0 ? geo.size.width * paid / total : 0)
                }
            }
            .frame(height: 8)
            HStack {
                Text("Оплачено \(paid.rub)")
                Spacer()
                Text("из \(total.rub)")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            if overdueCount > 0 {
                Label("Просрочено платежей: \(overdueCount)", systemImage: "exclamationmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(overdueRed)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(28)
    }
}

let overdueRed = Color(hex: 0xFF6B6B)

struct PaymentRow: View {
    let occurrence: Occurrence
    var early: Bool = false
    let onToggle: () -> Void

    private var payment: Payment { occurrence.payment }

    /// Статус под суммой: всегда короткий, чтобы не обрезался
    private var status: (text: String, color: Color, bold: Bool) {
        if occurrence.isPaid { return ("оплачено", .secondary, false) }
        let d = occurrence.date.daysFromToday
        if d < 0 { return ("просрочен", overdueRed, true) }
        if d == 0 { return ("сегодня", attention, true) }
        if d == 1 { return ("завтра", attention, true) }
        if d <= 7 { return ("через \(d) \(ruDays(d))", d <= 3 ? attention : .secondary, d <= 3) }
        return (occurrence.date.dayMonthShort, .secondary, false)
    }

    var body: some View {
        HStack(spacing: 12) {
            PaymentIcon(icon: payment.icon, image: payment.customImage, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(payment.title)
                        .font(.body.weight(.medium))
                        .strikethrough(occurrence.isPaid)
                        .lineLimit(1)
                    if payment.pinnedIncomeID != nil {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 6) {
                    Text(payment.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if early && !occurrence.isPaid {
                        Text("раньше срока")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accentBlue)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(accentBlue.opacity(0.2)))
                            .fixedSize()
                    }
                    if let progress = occurrence.progress {
                        Text(progress)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(.white.opacity(0.12)))
                            .fixedSize()
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(occurrence.amount.rub)
                    .foregroundStyle(occurrence.isPaid ? Color.secondary : moneyOut)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                Text(status.text)
                    .font(.footnote.weight(status.bold ? .semibold : .regular))
                    .foregroundStyle(status.color)
                    .lineLimit(1)
            }
            .fixedSize()
            Button(action: onToggle) {
                ZStack {
                    if occurrence.isPaid {
                        Circle().fill(accentBlue)
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AppTheme.current.onAccent)
                    } else {
                        Circle().strokeBorder(.white.opacity(0.4), lineWidth: 2)
                    }
                }
                .frame(width: 28, height: 28)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(occurrence.isPaid ? "Снять отметку об оплате" : "Отметить оплаченным")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .opacity(occurrence.isPaid ? 0.65 : 1)
    }
}

// MARK: - Группы по доходам

struct IncomeGroup: Identifiable {
    let id: String
    let slot: IncomeSlot?
    let items: [Occurrence]
    /// Платежи следующего месяца из этого же дохода
    var ahead: [Occurrence] = []
    /// Платежи прошлого месяца, на которые ушла часть этого дохода
    var behind: [Occurrence] = []
    /// Меньше нуля — не хватает в сумме или к дате одного из платежей
    var free: Double = 0

    var budget: Double { slot?.budget ?? 0 }

    private var all: [Occurrence] { items + ahead + behind }
    var left: Double { all.filter { !$0.isPaid }.reduce(0) { $0 + $1.amount } }
    var paid: Double { all.filter(\.isPaid).reduce(0) { $0 + $1.amount } }
    var done: Bool { !all.isEmpty && all.allSatisfy(\.isPaid) }

    var title: String {
        guard let slot else { return "Без источника" }
        return "\(slot.income.name) \(slot.date.dayMonth)"
    }
    /// Осталось, оплачено, свободно. Полоса — весь доход, а если его не хватает, то все платежи
    var shares: [SectionShare] {
        let short = free < 0
        let tint = short ? overdueRed : accentBlue
        let whole = max(budget, left + paid, 1)
        var out = [SectionShare(label: "осталось", value: left, part: left / whole, color: tint.opacity(0.4)),
                   SectionShare(label: "оплачено", value: paid, part: paid / whole, color: tint)]
        if slot != nil {
            out.append(SectionShare(label: short ? "не хватает" : "свободно", value: abs(free),
                                    color: .white.opacity(0.25), valueColor: short ? overdueRed : .primary))
        }
        return out
    }

    static func make(_ items: [Occurrence], ahead next: [Occurrence], behind previous: [Occurrence], _ alloc: Allocation,
                     period: Int) -> [IncomeGroup] {
        guard !alloc.slots.isEmpty else { return [] }
        let byslot = Dictionary(grouping: items) { alloc.slotIndex(for: $0) ?? -1 }
        // платежи следующего месяца, чей доход приходит в этом месяце
        var aheadBySlot: [Int: [Occurrence]] = [:]
        for o in next {
            guard let k = alloc.slotIndex(for: o), Period.of(alloc.slots[k].date) == period else { continue }
            aheadBySlot[k, default: []].append(o)
        }
        let behindBySlot = Dictionary(grouping: previous) { alloc.slotIndex(for: $0) ?? -1 }
        // Поступление с разовыми доходами видно, даже если платить из него нечего
        let withExtras = alloc.slots.indices.filter {
            !alloc.slots[$0].extras.isEmpty && Period.of(alloc.slots[$0].date) == period
        }
        let keys = Set(byslot.keys).union(aheadBySlot.keys).union(withExtras).sorted()
        return keys.map { k in
            let list = (byslot[k] ?? []).sorted { $0.date < $1.date }
            if k < 0 {
                return IncomeGroup(id: "none", slot: nil, items: list)
            }
            return IncomeGroup(id: alloc.slots[k].id, slot: alloc.slots[k], items: list,
                               ahead: (aheadBySlot[k] ?? []).sorted { $0.date < $1.date },
                               behind: (behindBySlot[k] ?? []).sorted { $0.date < $1.date },
                               free: alloc.free(k))
        }
    }
}

struct IncomePromptCard: View {
    var text = "Покажу, что оплачивать с аванса, а что с зарплаты"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                SymbolTile(symbol: "banknote.fill", color: Tint.green, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Укажи доходы").font(.body.weight(.semibold))
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card(24)
    }
}

/// Кнопка настроек внизу экрана «Платежи»
struct SettingsButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.85))
        .card(18)
    }
}
