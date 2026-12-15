import Foundation

enum RepayMode: String, CaseIterable, Identifiable {
    case term, payment
    var id: String { rawValue }
    var title: String { self == .term ? "Сократить срок" : "Уменьшить платёж" }
}

/// Аннуитетная математика кредита
enum Loan {
    /// Ежемесячный платёж для долга b на n месяцев при месячной ставке r
    static func annuity(_ b: Double, _ r: Double, _ n: Int) -> Double {
        guard n > 0 else { return b }
        guard r > 0 else { return b / Double(n) }
        return b * r / (1 - pow(1 + r, -Double(n)))
    }

    /// Долг, который гасится n платежами p при месячной ставке r
    static func presentValue(_ p: Double, _ r: Double, _ n: Int) -> Double {
        guard n > 0 else { return 0 }
        guard r > 0 else { return p * Double(n) }
        return p * (1 - pow(1 + r, -Double(n))) / r
    }

    struct Result {
        /// Сколько ещё платежей
        var months: Int
        /// Платёж после досрочного (первый)
        var payment: Double
        /// Проценты за весь оставшийся срок
        var interest: Double
        /// Всего заплатим банку (включая досрочные)
        var total: Double
    }

    /// Помесячная симуляция остатка срока.
    /// - lump: разовое досрочное сейчас, extra: досрочное каждый месяц после платежа.
    static func simulate(balance: Double, rate r: Double, payment: Double, months n: Int,
                         lump: Double = 0, extra: Double = 0, mode: RepayMode = .term) -> Result {
        var b = max(0, balance - lump)
        var total = min(lump, balance)
        var p = mode == .payment ? annuity(b, r, n) : payment
        let firstPayment = p
        var interest = 0.0
        var k = 0
        while b > 0.005 && k < 1200 {
            let i = b * r
            interest += i
            let pay = min(p, b + i)
            b = b + i - pay
            total += pay
            k += 1
            if extra > 0 && b > 0.005 {
                let e = min(extra, b)
                b -= e
                total += e
                if mode == .payment && n - k > 0 { p = annuity(b, r, n - k) }
            }
            // при «уменьшить платёж» срок не меняется: остаток копеек гасим последним платежом
            if mode == .payment && k >= n {
                total += b
                b = 0
            }
        }
        return Result(months: k, payment: firstPayment, interest: interest, total: total)
    }
}

extension Payment {
    var isCredit: Bool { isMonthly && endDate != nil }
    var monthlyRate: Double { interestRate / 1200 }

    func remainingCount(paid: Int) -> Int { max(0, (totalCount ?? 0) - paid) }

    /// Текущий остаток долга: введённый вручную (с учётом платежей после ввода) или расчётный
    func balance(paid: Int) -> Double {
        if let manual = balanceOverride {
            var b = manual
            for _ in 0..<max(0, paid - balanceAtPaidCount) {
                b = max(0, b * (1 + monthlyRate) - amount)
            }
            return b
        }
        return Loan.presentValue(amount, monthlyRate, remainingCount(paid: paid))
    }

    /// Переплата (проценты) за оставшийся срок без досрочных
    func remainingInterest(paid: Int) -> Double {
        let n = remainingCount(paid: paid)
        guard n > 0 else { return 0 }
        return Loan.simulate(balance: balance(paid: paid), rate: monthlyRate,
                             payment: amount, months: n).interest
    }

    /// Месяц последнего платежа, если гасить по графику
    var lastPaymentDate: Date? { lastPeriod.map { date(in: $0) } }
}
