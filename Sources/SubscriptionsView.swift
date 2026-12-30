import SwiftUI
import SwiftData

extension Payment {
    /// Регулярный платёж без срока окончания с отметкой «Подписка». Значок ни на что не влияет
    var isSubscription: Bool { (isMonthly || isYearly) && !isCredit && markedSubscription }

    /// Раньше подписку узнавали по значку, и со сменой значка она пропадала из «Подписок».
    /// Один раз ставим отметку: по значку, а сменившим значок — по названию
    static func migrateSubscriptions(_ ctx: ModelContext) {
        let key = "subscriptionsMarkedV1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        markSubscriptions(ctx, byTitle: true)
        UserDefaults.standard.set(true, forKey: key)
    }

    static func markSubscriptions(_ ctx: ModelContext, byTitle: Bool) {
        let all = (try? ctx.fetch(FetchDescriptor<Payment>())) ?? []
        for p in all where (p.isMonthly || p.isYearly) && !p.isCredit && !p.markedSubscription {
            if p.icon == "cat:subscription" || (byTitle && IconGuess.isSubscription(p.title)) {
                p.markedSubscription = true
            }
        }
        try? ctx.save()
    }

    /// Сколько выходит в месяц: годовую делим на двенадцать
    var monthlyCost: Double { isYearly ? amount / 12 : amount }

    /// Прошлая цена: напоминаем о подорожании три месяца
    var recentOldPrice: Double? {
        guard let previousAmount, let priceChangedAt, -priceChangedAt.daysFromToday < 90 else { return nil }
        return previousAmount
    }
}

/// Подписки внутри «Платежей»: сколько уходит и что спишут следующим
struct SubscriptionsContent: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.addNew) private var addNew
    @Query(sort: \Payment.dueDate) private var payments: [Payment]
    @Query private var records: [PaymentRecord]
    let open: (Payment) -> Void

    private struct Part: Identifiable {
        /// Месяц; 0 — ближайшая неделя
        let id: Int
        let title: String
        let list: [Occurrence]
    }

    var body: some View {
        let list = payments.filter(\.isSubscription)
        let month = list.reduce(0) { $0 + $1.monthlyCost }

        VStack(alignment: .leading, spacing: 22) {
            if list.isEmpty {
                EmptyScreen(icon: Image("EmptyPayments"),
                            title: "Подписок нет",
                            text: "Добавь первую, чтобы видеть, сколько уходит, и вовремя отказаться от лишней",
                            button: "Добавить подписку", reserved: 216) { addNew() }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Подписки в месяц").font(.subheadline).foregroundStyle(.secondary)
                    Text(month.rubWhole)
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(moneyOut)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("\((month * 12).rubWhole) в год")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .padding(.top, 4)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(28)

                ForEach(groups(list)) { g in
                    GlassSection(title: g.title) {
                        ForEach(Array(g.list.enumerated()), id: \.element.id) { i, o in
                            if i > 0 { RowDivider() }
                            row(o)
                        }
                    }
                }
            }
        }
    }

    /// Ближайшая неделя, остаток этого месяца, дальше по месяцам
    private func groups(_ list: [Payment]) -> [Part] {
        let ledger = Ledger(payments: list, records: records)
        // Прошедшее списание банк уже провёл, даже если его не отметили
        let next = list.compactMap { p in ledger.upcomingUnpaid(p, limit: 3).first { $0.date.daysFromToday >= 0 } }
            .sorted { $0.date < $1.date }
        let soon = next.filter { $0.date.daysFromToday <= 7 }
        let later = next.filter { $0.date.daysFromToday > 7 }
        var out: [Part] = soon.isEmpty ? [] : [Part(id: 0, title: "Скоро спишут", list: soon)]
        for (period, part) in Dictionary(grouping: later, by: { Period.of($0.date) }).sorted(by: { $0.key < $1.key }) {
            let shown = soon.contains { Period.of($0.date) == period }
            // Годовая подписка может попасть в тот же месяц следующего года
            let year = Period.diff(Period.current, period) >= 11 ? " \(period / 100)" : ""
            let name = Period.monthStart(period).monthPrepositional + year
            out.append(Part(id: period, title: "\(shown ? "Позже в" : "В") \(name)", list: part))
        }
        return out
    }

    private func row(_ o: Occurrence) -> some View {
        let p = o.payment
        let trial = p.trialEnd.map { Calendar.current.isDate($0, inSameDayAs: o.date) } ?? false
        return Button { open(p) } label: {
            HStack(spacing: 12) {
                PaymentIcon(icon: p.icon, image: p.customImage, size: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.title).font(.body.weight(.medium)).lineLimit(1)
                    Text(details(o, trial: trial))
                        .font(.footnote)
                        .foregroundStyle(trial ? attention : .secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(o.amount.rub)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(moneyOut)
                    .monospacedDigit()
                    .fixedSize()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { open(p) } label: { Label("Изменить", systemImage: "pencil") }
            Button(role: .destructive) {
                withAnimation { PaymentActions.delete(p, in: ctx) }
            } label: { Label("Удалить", systemImage: "trash") }
        }
    }

    private func details(_ o: Occurrence, trial: Bool) -> String {
        if trial { return "\(o.date.dayNear.lowercased()) кончится пробный" }
        var parts = [o.date.dayNear]
        if o.payment.isYearly { parts.append("раз в год") }
        if let old = o.payment.recentOldPrice { parts.append("было \(old.rub)") }
        return parts.joined(separator: ", ")
    }
}
