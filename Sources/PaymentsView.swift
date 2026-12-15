import SwiftUI
import SwiftData

struct PaymentsView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Payment.dueDate) private var payments: [Payment]
    @Query private var records: [PaymentRecord]
    @Query(sort: \Income.day) private var incomes: [Income]
    @Query private var expenses: [Expense]
    @AppStorage("balanceLoad") private var balance = true
    @Binding var month: Date
    @State private var editing: Payment?
    @State private var showIncomes = false
    @Environment(\.openAppearance) private var openAppearance

    var body: some View {
        let ledger = Ledger(payments: payments, records: records)
        let period = Period.of(month)
        let monthItems = ledger.occurrences(in: period)
        let overdue = period == Period.current ? ledger.overdue(before: period) : []
        let upcoming = overdue + monthItems.filter { !$0.isPaid }
        let paid = monthItems.filter(\.isPaid)
        let total = (monthItems + overdue).reduce(0) { $0 + $1.amount }
        let paidSum = paid.reduce(0) { $0 + $1.amount }
        let incomeSum = incomes.reduce(0) { $0 + $1.amount }
        let spent = expenses
            .filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
        let alloc = incomes.isEmpty ? Allocation.empty
            : Allocator.compute(ledger: ledger, incomes: incomes, period: period, balance: balance)
        let groups = IncomeGroup.make(monthItems, alloc)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenHeader(subtitle: month.monthTitle, title: "Платежи", month: $month)
                if !incomes.isEmpty {
                    FreeMoneyCard(income: incomeSum, payments: total, spent: spent) { showIncomes = true }
                }
                SummaryCard(left: total - paidSum, paid: paidSum, total: total,
                            overdueCount: upcoming.filter { $0.date.daysFromToday < 0 }.count)

                if upcoming.isEmpty && paid.isEmpty {
                    EmptyCard(symbol: "creditcard",
                              title: "Платежей нет",
                              text: "Нажми + внизу, чтобы добавить кредит или платёж")
                } else if incomes.isEmpty {
                    IncomePromptCard { showIncomes = true }
                }

                if incomes.isEmpty {
                    if !upcoming.isEmpty {
                        GlassSection(title: "Предстоящие") { rows(upcoming, alloc) }
                    }
                    if !paid.isEmpty {
                        GlassSection(title: "Оплачено") { rows(paid, alloc) }
                    }
                } else {
                    if !overdue.isEmpty {
                        GlassSection(title: "Просрочено", trailing: "оплатить сейчас",
                                     trailingColor: overdueRed) { rows(overdue, alloc) }
                    }
                    ForEach(groups) { g in
                        GlassSection(title: g.title, trailing: g.trailing, trailingColor: g.trailingColor,
                                     progress: g.slot == nil ? nil : g.ratio,
                                     progressColor: g.free < 0 ? overdueRed : accentBlue) {
                            rows(g.items, alloc)
                        }
                    }
                }

                HStack(spacing: 10) {
                    SettingsButton(title: "Доходы", symbol: "arrow.down.circle") { showIncomes = true }
                    SettingsButton(title: "Оформление", symbol: "paintpalette") { openAppearance() }
                }

            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .animation(.snappy, value: records.count)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .sheet(item: $editing) { p in
            PaymentEditor(payment: p, suggestedMonth: month)
        }
        .sheet(isPresented: $showIncomes) {
            IncomesEditor()
        }
    }

    @ViewBuilder
    private func rows(_ items: [Occurrence], _ alloc: Allocation) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, o in
            if index > 0 { RowDivider() }
            PaymentRow(occurrence: o, early: alloc.isEarly(o)) {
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

/// Сколько денег остаётся в месяце после обязательных платежей (и трат)
struct FreeMoneyCard: View {
    let income: Double
    let payments: Double
    let spent: Double
    let onTap: () -> Void

    var body: some View {
        let free = income - payments
        let afterSpent = free - spent
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(free >= 0 ? "Свободно в этом месяце" : "Не хватает в этом месяце")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(abs(free).rubWhole)
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(free >= 0 ? Color.green : overdueRed)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        Rectangle().fill(Color.orange)
                            .frame(width: max(2, geo.size.width * min(1, payments / max(income, 1))))
                        if free > 0 { Rectangle().fill(Color.green) }
                    }
                }
                .frame(height: 8)
                .clipShape(Capsule())
                HStack {
                    StatCell(label: "Доходы", value: income.rubWhole)
                    StatCell(label: "Платежи", value: payments.rubWhole, color: .orange)
                    StatCell(label: "После трат", value: afterSpent.rubWhole,
                             color: afterSpent >= 0 ? .primary : overdueRed)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card(28)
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
                        .fill(LinearGradient(colors: [accentBlue, .green], startPoint: .leading, endPoint: .trailing))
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
        if occurrence.isPaid { return ("оплачено", .green, false) }
        let d = occurrence.date.daysFromToday
        if d < 0 { return ("просрочен", overdueRed, true) }
        if d == 0 { return ("сегодня", .orange, true) }
        if d == 1 { return ("завтра", .orange, true) }
        if d <= 7 { return ("через \(d) \(ruDays(d))", d <= 3 ? .orange : .secondary, d <= 3) }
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
                    if payment.isMonthly {
                        Image(systemName: "repeat")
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
                            .foregroundStyle(Color(hex: 0x9DBDFF))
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
                        Circle().fill(Color.green)
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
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
    let load: Double

    var budget: Double { slot?.budget ?? 0 }
    var free: Double { budget - load }
    var ownSum: Double { items.reduce(0) { $0 + $1.amount } }
    var otherSum: Double { slot == nil ? 0 : load - ownSum }

    var ratio: Double { budget > 0 ? load / budget : 1 }

    var title: String {
        guard let slot else { return "Без источника" }
        return "\(slot.income.name) \(slot.date.dayMonth)"
    }
    var trailing: String {
        guard slot != nil else { return "нет дохода до срока" }
        if free < 0 { return "не хватает \((-free).rubWhole)" }
        return "свободно \(free.rubWhole)"
    }
    var trailingColor: Color { slot != nil && free < 0 ? overdueRed : .secondary }

    static func make(_ items: [Occurrence], _ alloc: Allocation) -> [IncomeGroup] {
        guard !alloc.slots.isEmpty else { return [] }
        let byslot = Dictionary(grouping: items) { alloc.slotIndex(for: $0) ?? -1 }
        return byslot.keys.sorted().map { k in
            let list = (byslot[k] ?? []).sorted { $0.date < $1.date }
            if k < 0 {
                return IncomeGroup(id: "none", slot: nil, items: list, load: list.reduce(0) { $0 + $1.amount })
            }
            return IncomeGroup(id: alloc.slots[k].id, slot: alloc.slots[k], items: list, load: alloc.load[k])
        }
    }
}

struct IncomePromptCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                SymbolTile(symbol: "arrow.down.circle.fill", color: .green, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Укажи доходы").font(.body.weight(.semibold))
                    Text("Покажу, что оплачивать с аванса, а что с зарплаты")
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
