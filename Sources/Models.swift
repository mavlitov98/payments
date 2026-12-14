import Foundation
import SwiftData

/// Обязательство: разовый платёж или ежемесячный (кредит, ипотека, связь…).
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
    /// Дата последнего платежа (окончание кредита); nil — бессрочно
    var endDate: Date?
    /// За сколько дней напомнить; -1 — не напоминать
    var remindDaysBefore: Int = 1
    /// "bank:<id>", "cat:<id>" или "custom"
    var icon: String = "cat:other"
    @Attribute(.externalStorage) var customImage: Data?
    var createdAt: Date = Date()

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

@Model
final class Expense {
    var id: UUID = UUID()
    var amount: Double = 0
    var date: Date = Date()
    var categoryRaw: String = "other"
    var note: String = ""

    init(amount: Double, date: Date, category: ExpenseCategory, note: String) {
        self.amount = amount
        self.date = date
        self.categoryRaw = category.rawValue
        self.note = note
    }

    var category: ExpenseCategory { ExpenseCategory(rawValue: categoryRaw) ?? .other }
}
