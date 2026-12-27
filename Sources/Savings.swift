import Foundation
import SwiftData
import SwiftUI

/// На что копим: покупка с ценой или копилка без суммы
@Model
final class Goal {
    var id: UUID = UUID()
    var title: String = ""
    /// Цена; 0 — копилка без суммы и срока
    var target: Double = 0
    var link: String = ""
    @Attribute(.externalStorage) var photo: Data?
    var priorityRaw: Int = 1
    /// К какому дню нужно накопить
    var deadline: Date?
    var createdAt: Date = Date()
    /// Когда куплено; nil — ещё копим
    var closedAt: Date?
    /// Откладывать свою сумму с каждого дохода вместо умного расчёта
    var isFixed: Bool = false
    /// Помним и при умном расчёте, чтобы вернуться к ней одним нажатием
    var fixedAmount: Double = 0

    init(title: String, target: Double) {
        self.title = title
        self.target = target
    }

    var priority: GoalPriority { GoalPriority(rawValue: priorityRaw) ?? .normal }
    var isJar: Bool { target <= 0 }
    var url: URL? { shopURL(link) }
}

/// Отложенные (+) или снятые (−) деньги
@Model
final class GoalEntry {
    var id: UUID = UUID()
    var goalID: UUID = UUID()
    var amount: Double = 0
    var date: Date = Date()
    /// Уже было накоплено, когда цель создали
    var isInitial: Bool = false
    /// Поступление дохода, с которого отложено; пусто — отложено просто так
    var slotKey: String = ""
    /// Подарок, премия, возврат: не уменьшает сумму, которую ждём с дохода
    var isExtra: Bool = false

    init(goalID: UUID, amount: Double, date: Date = .now, isInitial: Bool = false, slotKey: String = "",
         isExtra: Bool = false) {
        self.goalID = goalID
        self.amount = amount
        self.date = date
        self.isInitial = isInitial
        self.slotKey = slotKey
        self.isExtra = isExtra
    }
}

/// Ссылка из текста «Поделиться» магазина: берём первый адрес сайта
func shopURL(_ text: String) -> URL? {
    guard !text.isEmpty,
          let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    return detector.matches(in: text, range: range).compactMap(\.url)
        .first { ["http", "https"].contains($0.scheme?.lowercased() ?? "") }
}

/// Подсказка: сколько отложить с дохода и на что
struct SavingsHint {
    enum Kind { case now, skip, upcoming }
    let kind: Kind
    let slot: PlanSlot
    let amount: Double
    let parts: [PlanPart]
    /// Плюс — потратил меньше обычного, минус — больше
    var difference: Double = 0
    var budget: Budget?

    /// Откуда взялась сумма
    struct Budget {
        let income: Double
        let payments: Double
        let days: Int
        let share: Double
        /// Сколько выходит отложить по умному расчёту
        let amount: Double
        /// Обычные траты до следующего дохода
        let spending: Double
        /// Придержать: на следующем доходе не хватит
        let reserve: Double
        let until: Date
        /// Разовые доходы, которые уже пришли
        var extra: Double = 0

        /// Остаток дохода после платежей
        var free: Double { income + extra - payments }
        /// Остаток после платежей, жизни и запаса на следующий доход
        var rest: Double { max(0, free - spending - reserve) }
    }
}

/// Всё о накоплениях: сколько отложено, сколько можно отложить и когда накопится
struct SavingsBook {
    static let shareKey = "savingsShare"
    static let defaultShare = 0.7

    /// Месячная раскладка: откуда взялась сумма
    struct Month {
        let income: Double
        let payments: Double
        let spending: Double
        let saving: Double
    }

    let goals: [Goal]
    private let sums: [UUID: Double]
    /// Трат записано мало — расчёт приблизительный
    let isRough: Bool
    let hasIncomes: Bool
    let month: Month?
    let hint: SavingsHint?
    /// Поступления, с которых ещё можно отложить, на 10 лет вперёд
    private let slots: [PlanSlot]
    let forecasts: [UUID: GoalForecast]
    /// Раскладка по поступлению, для ближайших месяцев
    let budgets: [String: SavingsHint.Budget]

    init(goals: [Goal], entries: [GoalEntry], ledger: Ledger, incomes: [Income], expenses: [Expense], now: Date = .now) {
        let cal = Calendar.current
        let d = UserDefaults.standard
        let balance = d.object(forKey: "balanceLoad") as? Bool ?? true
        let share = d.object(forKey: Self.shareKey) as? Double ?? Self.defaultShare
        let today = cal.startOfDay(for: now)
        func days(_ a: Date, _ b: Date) -> Int { cal.dateComponents([.day], from: a, to: b).day ?? 0 }

        self.goals = goals
        var sums: [UUID: Double] = [:]
        for e in entries { sums[e.goalID, default: 0] += e.amount }
        self.sums = sums

        // Обычные траты считаем за последние 90 дней
        let past = expenses.filter { $0.date < today }
        let firstDay = past.map(\.date).min().map { cal.startOfDay(for: $0) }
        let from = max(firstDay ?? today, cal.date(byAdding: .day, value: -90, to: today) ?? today)
        let tracked = days(from, today)
        let daily = SavingsPlanner.dailySpend(past.filter { $0.date >= from }.map { ($0.categoryRaw, $0.amount) }, days: tracked)
        isRough = tracked < 60
        // Первую неделю о тратах почти ничего не известно, предлагаем вдвое осторожнее
        let useShare = tracked >= 7 ? share : share / 2

        let active = incomes.regular.filter { $0.amount > 0 }.count
        hasIncomes = active > 0
        let alloc = active == 0 ? Allocation.empty
            : Allocator.compute(ledger: ledger, incomes: incomes, period: Period.current, balance: balance)
        let all = alloc.slots
        let dayOf = all.map { cal.startOfDay(for: $0.date) }
        // У последнего месяца окна ещё не видны платежи следующего, его не берём
        let end = max(0, all.count - active)
        let current = dayOf.lastIndex { $0 <= today }
        let first = current ?? 0

        guard active > 0, first < end else {
            month = nil
            hint = nil
            slots = []
            forecasts = [:]
            budgets = [:]
            return
        }

        let range = Array(first..<end)
        let spend = range.map { k in k + 1 < all.count ? daily * Double(days(dayOf[k], dayOf[k + 1])) : 0 }
        func extra(_ k: Int) -> Double { all[k].arrived(by: today).reduce(0) { $0 + $1.amount } }
        // Разовые деньги, которых ещё нет на руках, могут покрыть платежи и траты, но откладывать их рано
        let free = range.enumerated().map { i, k -> Double in
            let rest = alloc.free(k) - spend[i]
            let pending = all[k].extras.reduce(0) { $0 + $1.amount } - extra(k)
            return pending > 0 && rest > 0 ? max(0, rest - pending) : rest
        }
        let caps = SavingsPlanner.capacity(free: free, share: useShare)
        let reserves = SavingsPlanner.reserves(free: free)
        func budget(_ i: Int) -> SavingsHint.Budget? {
            let k = range[i]
            guard k + 1 < all.count else { return nil }
            return .init(income: all[k].income.budget, payments: alloc.load[k], days: days(dayOf[k], dayOf[k + 1]),
                         share: useShare, amount: caps[i], spending: spend[i], reserve: reserves[i], until: dayOf[k + 1],
                         extra: extra(k))
        }
        var plan = range.enumerated().map { i, k in
            PlanSlot(key: Self.key(all[k]), incomeID: all[k].income.id, name: all[k].income.name,
                     date: dayOf[k], amount: caps[i])
        }

        budgets = Dictionary(plan.indices.compactMap { i in budget(i).map { (plan[i].key, $0) } },
                             uniquingKeysWith: { a, _ in a })

        // Средний месяц по трём ближайшим
        let near = Array(plan.indices.dropFirst(current == nil ? 0 : 1).prefix(active * 3))
        if near.count == active * 3 {
            func avg(_ v: (Int) -> Double) -> Double { near.reduce(0) { $0 + v($1) } / 3 }
            month = Month(income: avg { all[range[$0]].income.budget }, payments: avg { alloc.load[range[$0]] },
                          spending: avg { spend[$0] }, saving: SavingsPlanner.rounded(avg { plan[$0].amount }))
        } else {
            month = nil
        }

        let open = goals.filter { g in g.closedAt == nil && (g.isJar || g.target - (sums[g.id] ?? 0) > 0.5) }
            .map { Self.planGoal($0, saved: sums[$0.id] ?? 0) }

        // Пришедший доход: подсказку показываем 10 дней, пока с него не отложили
        var nowHint: SavingsHint?
        if let c = current {
            let slot = plan[0]
            let since = entries.filter { !$0.isInitial && !$0.isExtra && $0.amount > 0 && $0.date >= slot.date }
            // Пришла подработка — предлагаем снова, уже с учётом того, что отложил раньше
            let lastExtra = all[c].arrived(by: today)
                .map { max(cal.startOfDay(for: $0.onceDate ?? now), $0.createdAt) }.max()
            let settled = since.contains { $0.slotKey == slot.key && $0.date >= (lastExtra ?? slot.date) }
            let fresh = days(max(slot.date, lastExtra.map { cal.startOfDay(for: $0) } ?? slot.date), today) <= 10
            if fresh && !settled {
                var amount = slot.amount
                var diff = 0.0
                // Насколько траты между прошлым доходом и этим отличались от обычных
                if tracked >= 30, c > 0, let firstDay, firstDay <= dayOf[c - 1] {
                    let usual = daily * Double(days(dayOf[c - 1], dayOf[c]))
                    let actual = expenses.filter { $0.date >= dayOf[c - 1] && $0.date < dayOf[c] }
                        .reduce(0) { $0 + $1.amount }
                    if abs(usual - actual) >= max(500, usual * 0.1) {
                        diff = usual - actual
                        amount = SavingsPlanner.rounded(min(max(0, amount + diff * useShare), amount * 2))
                    }
                }
                let changed = amount != slot.amount
                let already = since.reduce(0) { $0 + $1.amount }
                let rest = max(0, amount - already)
                var done: [UUID: Double] = [:]
                for e in since { done[e.goalID, default: 0] += e.amount }
                let parts = SavingsPlanner.split(rest, open, done: done)
                let sum = parts.reduce(0) { $0 + $1.amount }
                // Своя сумма от трат не зависит, объяснять разницу незачем
                if !open.contains(where: { $0.fixed == nil }) { diff = 0 }
                if sum > 0 {
                    nowHint = SavingsHint(kind: .now, slot: slot, amount: sum, parts: parts,
                                          difference: changed ? diff : 0, budget: budget(0))
                } else if amount == 0 && already == 0 && !open.isEmpty {
                    nowHint = SavingsHint(kind: .skip, slot: slot, amount: 0, parts: [],
                                          difference: changed ? diff : 0, budget: budget(0))
                }
                plan[0].amount = rest
                plan[0].done = done
            } else {
                plan[0].closed = true
            }
        }

        if let nowHint {
            hint = nowHint
        } else if let next = plan.dropFirst(current == nil ? 0 : 1).first, !open.isEmpty {
            let parts = SavingsPlanner.split(next.amount, open)
            hint = SavingsHint(kind: .upcoming, slot: next, amount: parts.reduce(0) { $0 + $1.amount }, parts: parts,
                               budget: budget(current == nil ? 0 : 1))
        } else {
            hint = nil
        }

        slots = SavingsPlanner.extended(plan, perMonth: active)
        forecasts = SavingsPlanner.forecast(slots, open)
    }

    static func load(_ ctx: ModelContext) -> SavingsBook {
        func all<T: PersistentModel>(_ type: T.Type) -> [T] { (try? ctx.fetch(FetchDescriptor<T>())) ?? [] }
        return SavingsBook(goals: all(Goal.self), entries: all(GoalEntry.self),
                           ledger: Ledger(payments: all(Payment.self), records: all(PaymentRecord.self)),
                           incomes: all(Income.self), expenses: all(Expense.self))
    }

    private static func key(_ s: IncomeSlot) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: s.date)
        return "\(s.income.id.uuidString)-\((c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0))"
    }

    private static func planGoal(_ g: Goal, saved: Double) -> PlanGoal {
        PlanGoal(id: g.id, priority: g.priority, left: g.isJar ? nil : max(0, g.target - saved),
                 fixed: g.isFixed ? g.fixedAmount : nil, created: g.createdAt)
    }

    func saved(_ g: Goal) -> Double { max(0, sums[g.id] ?? 0) }
    func left(_ g: Goal) -> Double { max(0, g.target - saved(g)) }
    func ratio(_ g: Goal) -> Double { g.target > 0 ? min(1, saved(g) / g.target) : 0 }
    func isReady(_ g: Goal) -> Bool { !g.isJar && g.closedAt == nil && left(g) <= 0.5 }

    var total: Double { goals.filter { $0.closedAt == nil }.reduce(0) { $0 + saved($1) } }

    /// Копим сейчас: по приоритету
    var active: [Goal] {
        goals.filter { $0.closedAt == nil }
            .sorted { PlanGoal.order(Self.planGoal($0, saved: 0), Self.planGoal($1, saved: 0)) }
    }

    var closed: [Goal] {
        goals.filter { $0.closedAt != nil }.sorted { ($0.closedAt ?? .now) > ($1.closedAt ?? .now) }
    }

    func title(_ id: UUID) -> String { goals.first { $0.id == id }?.title ?? "" }

    /// Сколько отложить по плану: ближайший взнос, для своей суммы — она сама
    func planned(_ g: Goal) -> Double? {
        if let next = forecasts[g.id]?.steps.first?.amount { return next }
        return g.isFixed && g.fixedAmount > 0 ? min(g.fixedAmount, g.isJar ? .infinity : left(g)) : nil
    }

    // MARK: Прогноз

    /// Прогноз для цели из формы: ещё не сохранённой или изменённой
    func preview(id: UUID, target: Double, saved: Double, priority: GoalPriority, fixed: Double?,
                 created: Date) -> GoalForecast? {
        var open = openGoals
        open.removeAll { $0.id == id }
        open.append(PlanGoal(id: id, priority: priority, left: target > 0 ? max(0, target - saved) : nil,
                             fixed: fixed, created: created))
        return SavingsPlanner.forecast(slots, open)[id]
    }

    private var openGoals: [PlanGoal] {
        goals.filter { $0.closedAt == nil && ($0.isJar || left($0) > 0.5) }
            .map { Self.planGoal($0, saved: saved($0)) }
    }

    /// Не успеваем к сроку: сколько нужно с каждого дохода и поможет ли высокий приоритет
    func lateness(_ g: Goal) -> (perIncome: Double?, raiseHelps: Bool)? {
        guard let deadline = g.deadline, g.closedAt == nil, !g.isJar, left(g) > 0.5, hasIncomes else { return nil }
        let day = Calendar.current.startOfDay(for: deadline)
        if let finish = forecasts[g.id]?.finish, finish <= day { return nil }
        var raised = false
        if g.priority != .high, !g.isFixed,
           let finish = preview(id: g.id, target: g.target, saved: saved(g), priority: .high, fixed: nil,
                                created: g.createdAt)?.finish {
            raised = finish <= day
        }
        return (perIncome(g), raised)
    }

    /// Сколько откладывать с каждого дохода, чтобы успеть к сроку
    func perIncome(_ g: Goal) -> Double? {
        guard let deadline = g.deadline, !g.isJar, left(g) > 0.5 else { return nil }
        let day = Calendar.current.startOfDay(for: deadline)
        let today = Calendar.current.startOfDay(for: .now)
        let count = slots.filter { $0.date > today && $0.date <= day }.count
        return count > 0 ? (left(g) / Double(count) / 100).rounded(.up) * 100 : nil
    }

    /// Первый доход, на котором своих сумм больше, чем свободных денег
    func shortage(_ g: Goal) -> (slot: PlanSlot, rest: Double, lack: Double)? {
        guard g.isFixed else { return nil }
        let fixed = goals.filter { $0.isFixed && $0.closedAt == nil }
        for step in forecasts[g.id]?.steps ?? [] {
            guard let b = budgets[step.slot.key] else { continue }
            let sum = fixed.reduce(0) { total, goal in
                total + (forecasts[goal.id]?.steps.first { $0.slot.key == step.slot.key }?.amount ?? 0)
            }
            if sum - b.rest >= 100 { return (step.slot, b.rest, sum - b.rest) }
        }
        return nil
    }

    /// С чего начать, когда выбирают свою сумму: чтобы успеть к сроку, иначе ближайшая по расчёту
    func suggestedFixed(_ g: Goal) -> Double {
        if let per = perIncome(g) { return per }
        let next = SavingsPlanner.rounded(forecasts[g.id]?.steps.first?.amount ?? 0)
        return next > 0 ? next : 5_000
    }

    /// Ближайшие напоминания в дни доходов
    var reminders: [(slot: PlanSlot, amount: Double, parts: [PlanPart])] {
        var open = openGoals
        var out: [(slot: PlanSlot, amount: Double, parts: [PlanPart])] = []
        for slot in slots.prefix(12) where !slot.closed && out.count < 3 {
            let parts = SavingsPlanner.split(slot.amount, open, done: slot.done)
            guard !parts.isEmpty else { continue }
            out.append((slot, parts.reduce(0) { $0 + $1.amount }, parts))
            for p in parts {
                if let i = open.firstIndex(where: { $0.id == p.goalID }), let left = open[i].left {
                    open[i].left = left - p.amount
                }
            }
        }
        return out
    }
}

extension Date {
    /// «в апреле», «в апреле 2028»
    var inMonth: String {
        let cal = Calendar.current
        let year = cal.component(.year, from: self)
        let far = Period.diff(Period.current, Period.of(self)) >= 12
        return "в \(monthPrepositional)" + (far ? " \(year)" : "")
    }
}

enum GoalActions {
    static func setClosed(_ g: Goal, _ closed: Bool, in ctx: ModelContext) {
        g.closedAt = closed ? .now : nil
        finish(ctx)
    }

    static func setFixed(_ g: Goal, _ fixed: Bool, start: Double, in ctx: ModelContext) {
        if fixed && g.fixedAmount <= 0 { g.fixedAmount = start }
        g.isFixed = fixed
        finish(ctx)
    }

    static func raisePriority(_ g: Goal, in ctx: ModelContext) {
        g.priorityRaw = GoalPriority.high.rawValue
        finish(ctx)
    }

    static func delete(_ e: GoalEntry, in ctx: ModelContext) {
        ctx.delete(e)
        finish(ctx)
    }

    static func delete(_ g: Goal, in ctx: ModelContext) {
        let id = g.id
        let mine = (try? ctx.fetch(FetchDescriptor<GoalEntry>(predicate: #Predicate { $0.goalID == id }))) ?? []
        mine.forEach(ctx.delete)
        ctx.delete(g)
        finish(ctx)
    }

    static func finish(_ ctx: ModelContext) {
        try? ctx.save()
        Reminders.refresh(ctx)
    }
}
