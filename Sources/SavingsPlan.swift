import Foundation

/// Приоритет цели: деньги сначала идут на высокий, потом на обычный, потом на низкий
enum GoalPriority: Int, CaseIterable, Identifiable {
    case high, normal, low
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .high: "Высокий"
        case .normal: "Обычный"
        case .low: "Низкий"
        }
    }
}

/// Цель глазами расчёта
struct PlanGoal {
    let id: UUID
    var priority: GoalPriority
    /// Сколько осталось накопить; nil — копилка без суммы
    var left: Double?
    let created: Date

    static func order(_ a: PlanGoal, _ b: PlanGoal) -> Bool {
        if (a.left == nil) != (b.left == nil) { return b.left == nil }   // копилки последними
        if a.priority != b.priority { return a.priority.rawValue < b.priority.rawValue }
        return a.created < b.created
    }
}

/// Поступление дохода и сколько с него можно отложить
struct PlanSlot {
    let key: String
    let incomeID: UUID
    let name: String
    let date: Date
    var amount: Double
}

struct PlanPart {
    let goalID: UUID
    let amount: Double
}

/// Сколько идёт на цель с конкретного поступления
struct PlanShare {
    let slot: PlanSlot
    let amount: Double
}

struct GoalForecast {
    /// Когда на цель пойдут первые деньги
    var start: Date?
    /// Когда накопится вся сумма; nil — не раньше чем через 10 лет
    var finish: Date?
    /// Ближайшая сумма с каждого дохода
    var parts: [PlanShare] = []
}

/// Чистый расчёт накоплений, без базы и экрана
enum SavingsPlanner {
    /// Округляем вниз: крупные суммы до 500 ₽, мелкие до 100 ₽
    static func rounded(_ v: Double) -> Double {
        let step: Double = v >= 2_000 ? 500 : 100
        return max(0, (v / step).rounded(.down) * step)
    }

    /// Обычные траты в день. Пока записей меньше месяца, самую крупную покупку в каждой категории
    /// считаем раз в месяц: стрижка или заправка на первой неделе не значит, что так будет каждую неделю.
    /// С 30-го дня это простое среднее.
    static func dailySpend(_ items: [(category: String, amount: Double)], days: Int) -> Double {
        guard days > 0 else { return 0 }
        let scale = 30 / Double(days)
        let month = Dictionary(grouping: items, by: { $0.category }).values.reduce(0.0) { sum, group in
            let total = group.reduce(0) { $0 + $1.amount }
            let biggest = group.map(\.amount).max() ?? 0
            return sum + biggest * min(1, scale) + (total - biggest) * scale
        }
        return month / 30
    }

    /// Сколько придержать с каждого поступления, чтобы хватило до конца следующих
    static func reserves(free: [Double]) -> [Double] {
        var out = Array(repeating: 0.0, count: free.count)
        for k in free.indices.reversed().dropFirst() {
            out[k] = max(0, out[k + 1] - free[k + 1])
        }
        return out
    }

    /// Сколько отложить с каждого поступления. `free` — остаток после платежей и обычных трат.
    /// Если на следующем поступлении денег не хватит, недостачу оставляем с предыдущего.
    static func capacity(free: [Double], share: Double) -> [Double] {
        zip(free, reserves(free: free)).map { rounded(max(0, $0 - $1) * share) }
    }

    /// Делит сумму между целями: по приоритету, при равном — поровну, копилкам — что осталось
    static func split(_ amount: Double, _ goals: [PlanGoal]) -> [PlanPart] {
        let sorted = goals.filter { ($0.left ?? 1) > 0.5 }.sorted(by: PlanGoal.order)
        var left = amount
        var got: [UUID: Double] = [:]

        func fill(_ group: [PlanGoal]) {
            var open = group
            while left > 0.5 && !open.isEmpty {
                let part = left / Double(open.count)
                let full = open.filter { ($0.left ?? .infinity) <= part }
                if full.isEmpty {
                    // Ровные суммы, остаток от округления — первой цели
                    let even = open.count == 1 ? part : (part / 100).rounded(.down) * 100
                    for g in open.dropFirst() { got[g.id] = even }
                    let first = min(left - even * Double(open.count - 1), open[0].left ?? .infinity)
                    got[open[0].id] = first
                    left = 0
                } else {
                    for g in full {
                        got[g.id] = g.left ?? 0
                        left -= g.left ?? 0
                    }
                    open.removeAll { g in full.contains { $0.id == g.id } }
                }
            }
        }

        for p in GoalPriority.allCases { fill(sorted.filter { $0.left != nil && $0.priority == p }) }
        for p in GoalPriority.allCases { fill(sorted.filter { $0.left == nil && $0.priority == p }) }
        return sorted.compactMap { g in
            guard let sum = got[g.id], sum > 0.5 else { return nil }
            return PlanPart(goalID: g.id, amount: sum)
        }
    }

    /// Прогоняет поступления по порядку и смотрит, когда закроется каждая цель
    static func forecast(_ slots: [PlanSlot], _ goals: [PlanGoal]) -> [UUID: GoalForecast] {
        var goals = goals
        var out = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, GoalForecast()) })
        for slot in slots where slot.amount > 0 {
            for part in split(slot.amount, goals) {
                guard let i = goals.firstIndex(where: { $0.id == part.goalID }) else { continue }
                var f = out[part.goalID] ?? GoalForecast()
                if f.start == nil { f.start = slot.date }
                let share = PlanShare(slot: slot, amount: part.amount)
                if let k = f.parts.firstIndex(where: { $0.slot.incomeID == slot.incomeID }) {
                    // Первый раз достался только остаток от другой цели — показываем обычную сумму
                    let was = f.parts[k]
                    if was.slot.date == f.start, was.amount < was.slot.amount, was.amount < part.amount {
                        f.parts[k] = share
                    }
                } else {
                    f.parts.append(share)
                }
                if let left = goals[i].left {
                    goals[i].left = left - part.amount
                    if left - part.amount <= 0.5 { f.finish = slot.date }
                }
                out[part.goalID] = f
            }
            if !goals.contains(where: { ($0.left ?? 0) > 0.5 }) && !goals.contains(where: { $0.left == nil }) { break }
        }
        return out
    }

    /// Продлевает поступления на 10 лет вперёд, повторяя последние три месяца
    static func extended(_ slots: [PlanSlot], perMonth: Int) -> [PlanSlot] {
        let tail = Array(slots.suffix(perMonth * 3))
        guard perMonth > 0, tail.count == perMonth * 3 else { return slots }
        var out = slots
        for i in 1...36 {
            for s in tail {
                guard let date = Calendar.current.date(byAdding: .month, value: 3 * i, to: s.date) else { continue }
                out.append(PlanSlot(key: "\(s.key)+\(i)", incomeID: s.incomeID, name: s.name, date: date, amount: s.amount))
            }
        }
        return out
    }
}
