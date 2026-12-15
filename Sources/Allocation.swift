import Foundation

/// Конкретное поступление дохода (например, «Зарплата 25 декабря»)
struct IncomeSlot: Identifiable {
    let income: Income
    let date: Date
    var id: String { "\(income.id.uuidString)-\(Int(date.timeIntervalSince1970))" }
    var budget: Double { income.budget }
}

/// Результат распределения платежей по поступлениям
struct Allocation {
    let slots: [IncomeSlot]
    /// occurrence.id → индекс поступления, из которого платить
    let assigned: [String: Int]
    /// occurrence.id → поступление «по сроку» (последнее до даты платежа)
    let natural: [String: Int]
    /// Нагрузка на каждое поступление (все платежи, включая соседние месяцы)
    let load: [Double]

    static let empty = Allocation(slots: [], assigned: [:], natural: [:], load: [])

    func slotIndex(for o: Occurrence) -> Int? { assigned[o.id] }

    /// Платёж оплачивается раньше, чем «положено» по сроку
    func isEarly(_ o: Occurrence) -> Bool {
        guard let a = assigned[o.id], let n = natural[o.id] else { return false }
        return a < n
    }

    func free(_ k: Int) -> Double { slots[k].budget - load[k] }
}

/// Распределение платежей по доходам.
///
/// Правила (по убыванию важности):
/// 1. По умолчанию платёж оплачивается из последнего поступления до срока.
///    Автоматически его можно перенести только на предыдущее поступление
///    и не раньше чем за 21 день до срока.
/// 2. Закреплённые вручную платежи не двигаются.
/// 3. Минимизируется нехватка денег (дефицит) в каждом поступлении.
/// 4. В каждом поступлении стараемся оставить запас 10% бюджета.
/// 5. Каждый перенос раньше срока «стоит» до 10% суммы платежа (чем раньше — тем дороже),
///    поэтому без нужды платежи не двигаются.
///
/// Решается точно динамическим программированием по цепочке поступлений:
/// выбор для поступления k — какие из «его» платежей перенести на k−1.
enum Allocator {
    private static let maxMovable = 8
    private static let maxEarlyDays = 21

    /// Окно расчёта — 3 месяца назад и 12 вперёд от текущего, чтобы все экраны видели один расклад.
    /// Если смотрим месяц за пределами окна, окно строится вокруг него.
    static func compute(ledger: Ledger, incomes: [Income], period: Int, balance: Bool) -> Allocation {
        let now = Period.current
        let inWindow = Period.diff(now, period) >= -2 && Period.diff(now, period) <= 11
        let anchor = inWindow ? now : period
        return compute(ledger: ledger, incomes: incomes, from: Period.add(anchor, -3),
                       months: 16, balance: balance)
    }

    private static func compute(ledger: Ledger, incomes: [Income], from first: Int, months: Int,
                                balance: Bool) -> Allocation {
        let active = incomes.filter { $0.amount > 0 }
        guard !active.isEmpty else { return .empty }
        let cal = Calendar.current

        var slots: [IncomeSlot] = []
        for q in (0..<months).map({ Period.add(first, $0) }) {
            for inc in active { slots.append(IncomeSlot(income: inc, date: inc.date(in: q))) }
        }
        slots.sort { $0.date < $1.date }
        let slotDays = slots.map { cal.startOfDay(for: $0.date) }
        let n = slots.count

        // Платежи окна (кроме первого месяца — для него нет предыдущих поступлений)
        let occs = (1..<months).flatMap { ledger.occurrences(in: Period.add(first, $0)) }

        var natural: [String: Int] = [:]
        var assigned: [String: Int] = [:]
        var fixedLoad = Array(repeating: 0.0, count: n)
        var movable = Array(repeating: [(id: String, amount: Double, penalty: Double)](), count: n)

        for o in occs {
            let day = cal.startOfDay(for: o.date)
            guard let earliest = cal.date(byAdding: .day, value: -31, to: day) else { continue }
            let cands = slots.indices.filter { slotDays[$0] <= day && slotDays[$0] > earliest }
            guard let nat = cands.last else { continue }   // нет дохода до срока — без источника
            natural[o.id] = nat

            if let pin = o.payment.pinnedIncomeID,
               let k = cands.last(where: { slots[$0].income.id == pin }) {
                assigned[o.id] = k
                fixedLoad[k] += o.amount
            } else if balance, nat > 0, cands.contains(nat - 1),
                      let early = cal.dateComponents([.day], from: slotDays[nat - 1], to: day).day,
                      early <= maxEarlyDays {
                movable[nat].append((o.id, o.amount, o.amount * 0.1 * Double(early) / Double(maxEarlyDays)))
            } else {
                assigned[o.id] = nat
                fixedLoad[nat] += o.amount
            }
        }

        // Ограничиваем перебор: двигаем только самые крупные платежи
        for k in 0..<n where movable[k].count > maxMovable {
            movable[k].sort { $0.amount > $1.amount }
            for x in movable[k][maxMovable...] {
                assigned[x.id] = k
                fixedLoad[k] += x.amount
            }
            movable[k] = Array(movable[k][..<maxMovable])
        }

        // Суммы и штрафы по всем подмножествам (маскам) переносимых платежей
        func masks(_ value: @escaping ((id: String, amount: Double, penalty: Double)) -> Double) -> [[Double]] {
            (0..<n).map { k in
                let items = movable[k]
                return (0..<(1 << items.count)).map { mask in
                    var s = 0.0
                    for (i, x) in items.enumerated() where mask & (1 << i) != 0 { s += value(x) }
                    return s
                }
            }
        }
        let maskSums = masks { $0.amount }
        let maskPenalty = masks { $0.penalty }
        let ownTotal = (0..<n).map { maskSums[$0].last ?? 0 }

        func cost(_ load: Double, _ budget: Double) -> Double {
            let deficit = max(0, load - budget)
            let bufferShort = max(0, budget * 0.1 - (budget - load))
            return deficit * 1_000 + bufferShort
        }

        // dp[k][m] — лучшая стоимость для поступлений k…n−1, если из k на k−1 перенесено подмножество m
        var dp = Array(repeating: [Double](), count: n)
        var next = Array(repeating: [Int](), count: n)
        for k in stride(from: n - 1, through: 0, by: -1) {
            let count = k == 0 ? 1 : maskSums[k].count          // из первого переносить некуда
            let nextCount = k + 1 < n ? maskSums[k + 1].count : 1
            dp[k] = Array(repeating: .infinity, count: count)
            next[k] = Array(repeating: 0, count: count)
            for m in 0..<count {
                let base = fixedLoad[k] + ownTotal[k] - maskSums[k][m]
                for nm in 0..<nextCount {
                    let inflow = k + 1 < n ? maskSums[k + 1][nm] : 0
                    let rest = k + 1 < n ? dp[k + 1][nm] : 0
                    let penalty = k + 1 < n ? maskPenalty[k + 1][nm] : 0
                    let c = cost(base + inflow, slots[k].budget) + penalty + rest
                    if c < dp[k][m] {
                        dp[k][m] = c
                        next[k][m] = nm
                    }
                }
            }
        }

        // Восстанавливаем решение
        var m = 0
        for k in 0..<n {
            for (i, x) in movable[k].enumerated() {
                assigned[x.id] = (m & (1 << i) != 0) ? k - 1 : k
            }
            m = next[k][m]
        }

        var load = Array(repeating: 0.0, count: n)
        for o in occs { if let k = assigned[o.id] { load[k] += o.amount } }

        return Allocation(slots: slots, assigned: assigned, natural: natural, load: load)
    }
}
