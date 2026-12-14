import Foundation
import SwiftData

/// Месяц как число yyyymm
enum Period {
    static func of(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month], from: d)
        return (c.year ?? 2000) * 100 + (c.month ?? 1)
    }

    static func monthStart(_ p: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: p / 100, month: p % 100, day: 1)) ?? .now
    }

    static func add(_ p: Int, _ n: Int) -> Int {
        let t = (p / 100) * 12 + (p % 100 - 1) + n
        return (t / 12) * 100 + t % 12 + 1
    }

    /// Сколько месяцев от a до b
    static func diff(_ a: Int, _ b: Int) -> Int {
        (b / 100 - a / 100) * 12 + (b % 100 - a % 100)
    }

    static var current: Int { of(.now) }
}

extension Payment {
    var startPeriod: Int { Period.of(dueDate) }

    /// Последний месяц платежей; nil — бессрочно
    var lastPeriod: Int? { isMonthly ? endDate.map(Period.of) : startPeriod }

    func occurs(in p: Int) -> Bool {
        guard p >= startPeriod else { return false }
        if let last = lastPeriod, p > last { return false }
        return true
    }

    /// Дата платежа в месяце p
    func date(in p: Int) -> Date {
        if !isMonthly { return dueDate }
        let cal = Calendar.current
        let start = Period.monthStart(p)
        let days = cal.range(of: .day, in: .month, for: start)?.count ?? 28
        return cal.date(from: DateComponents(year: p / 100, month: p % 100,
                                             day: min(anchorDay, days), hour: 12)) ?? start
    }

    /// Всего платежей (только если известен конец)
    var totalCount: Int? { lastPeriod.map { Period.diff(startPeriod, $0) + 1 } }

    func number(of p: Int) -> Int { Period.diff(startPeriod, p) + 1 }

    var bank: Bank? {
        icon.hasPrefix("bank:") ? Banks.byId(String(icon.dropFirst(5))) : nil
    }

    /// Подпись под названием: банк или категория
    var subtitle: String {
        if let bank { return bank.name }
        if icon.hasPrefix("cat:"), let c = PaymentCategory(rawValue: String(icon.dropFirst(4))) { return c.title }
        return isMonthly ? "Ежемесячно" : "Разовый"
    }
}

/// Конкретный платёж обязательства в конкретном месяце
struct Occurrence: Identifiable {
    let payment: Payment
    let period: Int
    let date: Date
    let record: PaymentRecord?

    var id: String { "\(payment.id.uuidString)-\(period)" }
    var isPaid: Bool { record != nil }
    var amount: Double { record?.amount ?? payment.amount }

    /// "7 из 120" — для кредитов с известным концом
    var progress: String? {
        guard let total = payment.totalCount, total > 1 else { return nil }
        return "\(payment.number(of: period)) из \(total)"
    }
}

/// Сводит обязательства и отметки об оплате в платежи по месяцам
struct Ledger {
    let payments: [Payment]
    private let paid: [String: PaymentRecord]
    private let paidCounts: [UUID: Int]

    init(payments: [Payment], records: [PaymentRecord]) {
        self.payments = payments
        var map: [String: PaymentRecord] = [:]
        var counts: [UUID: Int] = [:]
        for r in records {
            map["\(r.paymentID.uuidString)-\(r.period)"] = r
            counts[r.paymentID, default: 0] += 1
        }
        paid = map
        paidCounts = counts
    }

    func occurrence(_ p: Payment, _ period: Int) -> Occurrence {
        Occurrence(payment: p, period: period, date: p.date(in: period),
                   record: paid["\(p.id.uuidString)-\(period)"])
    }

    func occurrences(in period: Int) -> [Occurrence] {
        payments.filter { $0.occurs(in: period) }
            .map { occurrence($0, period) }
            .sorted { $0.date < $1.date }
    }

    /// Неоплаченные платежи из месяцев до period (не глубже 2 лет)
    func overdue(before period: Int) -> [Occurrence] {
        var out: [Occurrence] = []
        for p in payments {
            var q = max(p.startPeriod, Period.add(period, -24))
            while q < period {
                if p.occurs(in: q) {
                    let o = occurrence(p, q)
                    if !o.isPaid { out.append(o) }
                }
                q = Period.add(q, 1)
            }
        }
        return out.sorted { $0.date < $1.date }
    }

    /// Ближайшие неоплаченные платежи (для уведомлений)
    func upcomingUnpaid(_ p: Payment, limit: Int) -> [Occurrence] {
        var out: [Occurrence] = []
        var q = max(p.startPeriod, Period.current)
        var guardCount = 0
        while out.count < limit && p.occurs(in: q) && guardCount < 36 {
            let o = occurrence(p, q)
            if !o.isPaid { out.append(o) }
            q = Period.add(q, 1)
            guardCount += 1
        }
        return out
    }

    func paidCount(_ p: Payment) -> Int { paidCounts[p.id] ?? 0 }
}

enum PaymentActions {
    static func togglePaid(_ o: Occurrence, in ctx: ModelContext) {
        if let r = o.record {
            ctx.delete(r)
        } else {
            ctx.insert(PaymentRecord(paymentID: o.payment.id, period: o.period, amount: o.payment.amount))
        }
        try? ctx.save()
        Reminders.refresh(ctx)
    }

    static func delete(_ p: Payment, in ctx: ModelContext) {
        let id = p.id
        let records = (try? ctx.fetch(FetchDescriptor<PaymentRecord>(predicate: #Predicate { $0.paymentID == id }))) ?? []
        records.forEach(ctx.delete)
        ctx.delete(p)
        try? ctx.save()
        Reminders.refresh(ctx)
    }

    /// Перевод данных первой версии: отметки paidAt → PaymentRecord, склейка копий ежемесячных платежей
    static func migrateIfNeeded(_ ctx: ModelContext) {
        let all = (try? ctx.fetch(FetchDescriptor<Payment>())) ?? []
        guard all.contains(where: { $0.paidAt != nil || $0.spawnedNext }) else { return }

        for p in all where p.paidAt != nil {
            let r = PaymentRecord(paymentID: p.id, period: p.startPeriod, amount: p.amount)
            r.paidAt = p.paidAt ?? .now
            ctx.insert(r)
            p.paidAt = nil
        }
        try? ctx.save()

        let records = (try? ctx.fetch(FetchDescriptor<PaymentRecord>())) ?? []
        let groups = Dictionary(grouping: all.filter(\.isMonthly)) { "\($0.title)|\($0.amount)|\($0.icon)|\($0.anchorDay)" }
        for (_, group) in groups where group.count > 1 && group.contains(where: \.spawnedNext) {
            let sorted = group.sorted { $0.dueDate < $1.dueDate }
            let keep = sorted[0]
            for dup in sorted.dropFirst() {
                for r in records where r.paymentID == dup.id { r.paymentID = keep.id }
                ctx.delete(dup)
            }
        }
        for p in all { p.spawnedNext = false }
        try? ctx.save()
    }
}
