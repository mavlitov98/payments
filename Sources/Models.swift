import Foundation
import SwiftData

/// Обязательство: разовый платёж, ежемесячный (кредит, ипотека, связь…) или ежегодный (страховка).
/// Сами месяцы не хранятся — они считаются из расписания (см. Schedule.swift).
@Model
final class Payment {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    /// Дата первого (или единственного) платежа
    var dueDate: Date = Date()
    /// День месяца для ежемесячного платежа (31 → в коротких месяцах последний день)
    var anchorDay: Int = 1
    var isMonthly: Bool = false
    /// Раз в год в тот же день (страховка, налог); вместе с isMonthly не бывает
    var isYearly: Bool = false
    /// Дата последнего платежа (окончание кредита); nil — бессрочно
    var endDate: Date?
    /// За сколько дней напомнить; -1 — не напоминать
    var remindDaysBefore: Int = 1
    /// "bank:<id>", "cat:<id>" или "custom"
    var icon: String = "cat:other"
    @Attribute(.externalStorage) var customImage: Data?
    var createdAt: Date = Date()
    /// Закреплён за доходом (Income.id); nil — распределять автоматически
    var pinnedIncomeID: UUID?
    /// Процентная ставка по кредиту, % годовых (0 — не указана)
    var interestRate: Double = 0
    /// Остаток долга, введённый вручную (из приложения банка)
    var balanceOverride: Double?
    /// Сколько платежей было отмечено оплаченными, когда вводили остаток
    var balanceAtPaidCount: Int = 0

    /// Создан как подписка: остаётся в «Подписках» с любым значком
    var markedSubscription: Bool = false
    /// Когда кончится пробный период; nil — его нет
    var trialEnd: Date?
    /// Прошлая цена подписки и когда она выросла
    var previousAmount: Double?
    var priceChangedAt: Date?

    // Устаревшие поля первой версии — нужны только для миграции
    var paidAt: Date?
    var spawnedNext: Bool = false

    init(title: String, amount: Double, dueDate: Date, isMonthly: Bool, endDate: Date?,
         remindDaysBefore: Int, icon: String, customImage: Data? = nil) {
        self.title = title
        self.amount = amount
        self.dueDate = dueDate.noon
        self.anchorDay = Calendar.current.component(.day, from: dueDate)
        self.isMonthly = isMonthly
        self.endDate = endDate?.noon
        self.remindDaysBefore = remindDaysBefore
        self.icon = icon
        self.customImage = customImage
    }
}

/// Отметка «оплачено» за конкретный месяц обязательства
@Model
final class PaymentRecord {
    var id: UUID = UUID()
    var paymentID: UUID = UUID()
    /// Месяц в виде yyyymm, например 202612
    var period: Int = 0
    var amount: Double = 0
    var paidAt: Date = Date()

    init(paymentID: UUID, period: Int, amount: Double) {
        self.paymentID = paymentID
        self.period = period
        self.amount = amount
    }
}

/// Доход: ежемесячный (аванс, зарплата) или разовый
@Model
final class Income {
    var id: UUID = UUID()
    var name: String = ""
    /// Число месяца (31 → последний день короткого месяца)
    var day: Int = 10
    var amount: Double = 0
    /// Сколько оставлять себе с этого дохода, не отдавая на платежи
    var reserve: Double = 0
    var createdAt: Date = Date()
    /// День разового дохода (подработка, продажа); nil — доход каждый месяц
    var onceDate: Date?

    init(name: String, day: Int, amount: Double, onceDate: Date? = nil) {
        self.name = name
        self.day = day
        self.amount = amount
        self.onceDate = onceDate
    }

    var isOnce: Bool { onceDate != nil }

    /// Дата дохода в месяце p
    func date(in p: Int) -> Date {
        let cal = Calendar.current
        let start = Period.monthStart(p)
        let days = cal.range(of: .day, in: .month, for: start)?.count ?? 28
        return cal.date(from: DateComponents(year: p / 100, month: p % 100,
                                             day: min(max(day, 1), days), hour: 9)) ?? start
    }

    /// Сколько уходит на платежи
    var budget: Double { amount }
}

@Model
final class Expense {
    var id: UUID = UUID()
    var amount: Double = 0
    var date: Date = Date()
    var categoryRaw: String = "other"
    var note: String = ""
    /// Пробег на заправке; nil — не записан
    var odometer: Double?

    init(amount: Double, date: Date, category: ExpenseCategory, note: String) {
        self.amount = amount
        self.date = date
        self.categoryRaw = category.rawValue
        self.note = note
    }

    var category: ExpenseCategory { ExpenseCategory(rawValue: categoryRaw) ?? .other }
}

extension Array where Element == Income {
    /// Ежемесячные: по ним строятся поступления
    var regular: [Income] { filter { !$0.isOnce } }
    /// Разовые, сначала новые
    var once: [Income] { filter(\.isOnce).sorted { ($0.onceDate ?? .now) > ($1.onceDate ?? .now) } }
}
