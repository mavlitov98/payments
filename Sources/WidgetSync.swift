import SwiftUI
import SwiftData
import UIKit
import WidgetKit

/// Готовит данные для виджетов и забирает отметки, сделанные в виджете
enum WidgetSync {
    /// Отметки «оплачено» из виджета → записи в базе
    static func applyPending(_ ctx: ModelContext) {
        let pending = SharedStore.loadPending()
        guard !pending.isEmpty else { return }
        let records = (try? ctx.fetch(FetchDescriptor<PaymentRecord>())) ?? []
        let payments = (try? ctx.fetch(FetchDescriptor<Payment>())) ?? []
        let have = Set(records.map { "\($0.paymentID.uuidString)-\($0.period)" })
        for p in pending where !have.contains(p.occurrenceID) && payments.contains(where: { $0.id == p.paymentID }) {
            ctx.insert(PaymentRecord(paymentID: p.paymentID, period: p.period, amount: p.amount))
        }
        try? ctx.save()
        SharedStore.savePending([])
    }

    static func update(_ ctx: ModelContext) {
        let cal = Calendar.current
        let payments = (try? ctx.fetch(FetchDescriptor<Payment>())) ?? []
        let records = (try? ctx.fetch(FetchDescriptor<PaymentRecord>())) ?? []
        let incomes = (try? ctx.fetch(FetchDescriptor<Income>(sortBy: [SortDescriptor(\.day)]))) ?? []
        let ledger = Ledger(payments: payments, records: records)
        let period = Period.current
        let balanceLoad = UserDefaults.standard.object(forKey: "balanceLoad") as? Bool ?? true
        let alloc = incomes.regular.isEmpty ? Allocation.empty
            : Allocator.compute(ledger: ledger, incomes: incomes, period: period, balance: balanceLoad)

        var s = WidgetSnapshot()
        s.theme = AppTheme.current.id
        s.look = look(AppTheme.currentLook)
        s.period = period
        s.hasIncomes = !incomes.regular.isEmpty

        func group(_ o: Occurrence, overdue: Bool) -> String {
            if overdue { return "Просрочено" }
            if let k = alloc.slotIndex(for: o) {
                let slot = alloc.slots[k]
                return "\(slot.income.name) \(slot.date.dayMonth)"
            }
            return incomes.regular.isEmpty ? "Предстоящие" : "Без источника"
        }
        func item(_ o: Occurrence, overdue: Bool) -> WPayment {
            WPayment(id: o.id, paymentID: o.payment.id, period: o.period, title: o.payment.title,
                     subtitle: o.payment.subtitle, badge: badge(o.payment), amount: o.amount, date: o.date,
                     paid: o.isPaid, overdue: overdue, group: group(o, overdue: overdue))
        }
        s.payments = ledger.overdue(before: period).map { item($0, overdue: true) }
            + ledger.occurrences(in: period).map { item($0, overdue: false) }
            + (1...5).flatMap { ledger.occurrences(in: Period.add(period, $0)) }.map { item($0, overdue: false) }

        // Ближайшие доходы и сколько с них свободно
        let today = cal.startOfDay(for: .now)
        s.incomes = alloc.slots.indices
            .filter { alloc.slots[$0].date >= today }
            .prefix(2)
            .map { WIncome(title: alloc.slots[$0].income.name, date: alloc.slots[$0].date, free: alloc.free($0)) }

        // Долги
        let people = (try? ctx.fetch(FetchDescriptor<DebtPerson>())) ?? []
        let entries = (try? ctx.fetch(FetchDescriptor<DebtEntry>())) ?? []
        let book = DebtBook(people: people, entries: entries)
        s.people = people.compactMap { (p: DebtPerson) -> WPerson? in
            let b = book.balance(of: p)
            guard b != 0 else { return nil }
            let palette = DebtAvatar.palette
            let idx = palette.indices.contains(p.colorIndex) ? p.colorIndex
                : abs(p.name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % palette.count
            return WPerson(name: p.name, letter: String(p.name.prefix(1)).uppercased(),
                           color: palette[idx], balance: b, due: book.due(of: p))
        }
        .sorted { abs($0.balance) > abs($1.balance) }

        // Расходы
        let expenses = (try? ctx.fetch(FetchDescriptor<Expense>())) ?? []
        let monthStart = Date.now.startOfMonth
        let month = expenses.filter { $0.date >= monthStart }
        s.expMonth = month.reduce(0) { $0 + $1.amount }
        if let weekStart = cal.date(byAdding: .day, value: -6, to: today) {
            for e in expenses where e.date >= weekStart {
                s.expDays[cal.startOfDay(for: e.date), default: 0] += e.amount
            }
        }
        let byCat = Dictionary(grouping: month, by: \.category).mapValues { $0.reduce(0) { $0 + $1.amount } }
            .sorted { $0.value > $1.value }
        var split = byCat.prefix(4).map { wcat($0.key, sum: $0.value) }
        let rest = byCat.dropFirst(4).reduce(0) { $0 + $1.value }
        if rest > 0 { split.append(wcat(.other, sum: rest, title: "Остальное")) }
        s.expSplit = split

        // Частые категории за 90 дней, добиваем стандартными
        let since = cal.date(byAdding: .day, value: -90, to: today) ?? today
        var quick = Dictionary(grouping: expenses.filter { $0.date >= since }, by: \.category)
            .sorted { $0.value.count > $1.value.count }
            .map(\.key)
            .filter { $0 != .other }
        for c in [ExpenseCategory.groceries, .cafe, .taxi, .fuel, .marketplace] where !quick.contains(c) { quick.append(c) }
        s.quick = quick.prefix(4).map { wcat($0, sum: 0) }

        // Кредиты
        s.credits = payments.filter(\.isCredit).compactMap { (p: Payment) -> WCredit? in
            let paid = ledger.paidCount(p)
            guard p.remainingCount(paid: paid) > 0 else { return nil }
            return WCredit(title: p.title, badge: badge(p), balance: p.balance(paid: paid), monthly: p.amount,
                           paidCount: paid, totalCount: p.totalCount ?? 0, end: p.lastPaymentDate)
        }
        .sorted { $0.balance > $1.balance }

        SharedStore.save(s)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Виджеты берут из темы только цвета: пятна света вместо картинки
    private static func look(_ l: ThemeLook) -> WLook {
        WLook(bg: l.tint.mixed(.black, 0.78).hex, glow: l.tint.mixed(l.top, 0.4).mixed(.black, 0.25).hex,
              glow2: l.tint.mixed(l.bottom, 0.4).mixed(.black, 0.25).hex, accent: l.accent.hex)
    }

    private static func badge(_ p: Payment) -> WBadge {
        if let b = p.bank {
            return WBadge(letter: b.letter, color: b.color, darkText: b.dark, bank: b.id)
        }
        if p.icon.hasPrefix("cat:"), let c = PaymentCategory(rawValue: String(p.icon.dropFirst(4))) {
            return WBadge(symbol: c.symbol, color: hex(c.color))
        }
        return WBadge(letter: String(p.title.prefix(1)).uppercased(), color: hex(AppTheme.current.accent))
    }

    private static func wcat(_ c: ExpenseCategory, sum: Double, title: String? = nil) -> WCategory {
        WCategory(raw: c.rawValue, title: title ?? c.title, symbol: c.symbol, color: hex(c.color), sum: sum)
    }

    private static func hex(_ c: Color) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        func ch(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return ch(r) << 16 | ch(g) << 8 | ch(b)
    }
}
