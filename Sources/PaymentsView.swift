import SwiftUI
import SwiftData

struct PaymentsView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Payment.dueDate) private var payments: [Payment]
    @Query private var records: [PaymentRecord]
    @Query(sort: \Income.day) private var incomes: [Income]
    @AppStorage("balanceLoad") private var balance = true
    @Binding var month: Date
    @State private var editing: Payment?
    @State private var showIncomes = false

    var body: some View {
        let ledger = Ledger(payments: payments, records: records)
        let period = Period.of(month)
        let monthItems = ledger.occurrences(in: period)
        let overdue = period == Period.current ? ledger.overdue(before: period) : []
        let upcoming = overdue + monthItems.filter { !$0.isPaid }
        let paid = monthItems.filter(\.isPaid)
        let total = (monthItems + overdue).reduce(0) { $0 + $1.amount }
        let paidSum = paid.reduce(0) { $0 + $1.amount }
        let credits = payments.filter { $0.isMonthly && $0.endDate != nil }
        let alloc = incomes.isEmpty ? Allocation.empty
            : Allocator.compute(ledger: ledger, incomes: incomes, period: period, balance: balance)
        let groups = IncomeGroup.make(monthItems, alloc)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenHeader(subtitle: month.monthTitle, title: "Платежи", month: $month)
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
                    let cards = groups.filter { $0.slot != nil }
                    if !cards.isEmpty {
                        IncomeCardsRow(groups: cards) { showIncomes = true }
                    }
                    if !overdue.isEmpty {
                        GlassSection(title: "Просрочено", trailing: "оплатить сейчас",
                                     trailingColor: overdueRed) { rows(overdue, alloc) }
                    }
                    ForEach(groups) { g in
                        GlassSection(title: g.title, trailing: g.trailing, trailingColor: g.trailingColor) {
                            rows(g.items, alloc)
                            if g.otherSum >= 1 {
                                RowDivider()
                                Text("Ещё \(g.otherSum.rubWhole) из этого дохода уходит на платежи соседнего месяца")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }

                if !credits.isEmpty {
                    GlassSection(title: "Кредиты") {
                        ForEach(Array(credits.enumerated()), id: \.element.id) { index, p in
                            if index > 0 { RowDivider() }
                            CreditRow(payment: p, paidCount: ledger.paidCount(p))
                                .contentShape(Rectangle())
                                .onTapGesture { editing = p }
                        }
                    }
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
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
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

/// Строка кредита: прогресс выплат и остаток
struct CreditRow: View {
    let payment: Payment
    let paidCount: Int

    var body: some View {
        let total = payment.totalCount ?? 1
        let done = min(paidCount, total)
        let leftCount = total - done
        let leftSum = Double(leftCount) * payment.amount

        HStack(spacing: 12) {
            PaymentIcon(icon: payment.icon, image: payment.customImage, size: 42)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(payment.title).font(.body.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text("\(done) из \(total)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.12))
                        Capsule().fill(accentBlue)
                            .frame(width: geo.size.width * Double(done) / Double(max(total, 1)))
                    }
                }
                .frame(height: 6)
                HStack {
                    Text(leftCount == 0 ? "Выплачен" : "Осталось \(leftSum.rub)")
                        .foregroundStyle(leftCount == 0 ? Color.green : Color.primary)
                    Spacer()
                    if leftCount > 0 {
                        Text("ещё \(leftCount) мес.")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.footnote)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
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

    var title: String {
        guard let slot else { return "Без источника" }
        return "\(slot.income.name) \(slot.date.dayMonth)"
    }
    var trailing: String {
        guard slot != nil else { return "нет дохода до срока" }
        if free < 0 { return "не хватает \((-free).rubWhole)" }
        return "\(load.rubWholeNumber) из \(budget.rubWhole)"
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
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct IncomeCardsRow: View {
    let groups: [IncomeGroup]
    let onTap: () -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(groups) { g in
                    Button(action: onTap) { IncomeCard(group: g) }
                        .buttonStyle(.plain)
                        .containerRelativeFrame(.horizontal) { w, _ in
                            groups.count == 1 ? w : (w - 10) / 2
                        }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct IncomeCard: View {
    let group: IncomeGroup

    var body: some View {
        let slot = group.slot!
        let ratio = group.budget > 0 ? min(1, group.load / group.budget) : 1
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(slot.income.name)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(slot.date.dayMonthShort)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(slot.income.amount.rubWhole)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(group.free < 0
                              ? AnyShapeStyle(overdueRed)
                              : AnyShapeStyle(LinearGradient(colors: [accentBlue, .green],
                                                             startPoint: .leading, endPoint: .trailing)))
                        .frame(width: geo.size.width * ratio)
                }
            }
            .frame(height: 6)
            Text(group.free < 0 ? "не хватает \((-group.free).rubWhole)" : "свободно \(group.free.rubWhole)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(group.free < 0 ? overdueRed : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
