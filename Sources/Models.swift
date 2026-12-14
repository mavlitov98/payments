import Foundation
import SwiftData

@Model
final class Payment {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    var dueDate: Date = Date()
    /// День месяца, на который назначен ежемесячный платёж (чтобы 31-е не «съезжало»)
    var anchorDay: Int = 1
    var isMonthly: Bool = false
    /// За сколько дней напомнить; -1 — не напоминать
    var remindDaysBefore: Int = 1
    /// "bank:<id>", "cat:<id>" или "custom"
    var icon: String = "cat:other"
    @Attribute(.externalStorage) var customImage: Data?
    var paidAt: Date?
    var spawnedNext: Bool = false

    init(title: String, amount: Double, dueDate: Date, isMonthly: Bool,
         remindDaysBefore: Int, icon: String, customImage: Data? = nil) {
        self.title = title
        self.amount = amount
        self.dueDate = dueDate.noon
        self.anchorDay = Calendar.current.component(.day, from: dueDate)
        self.isMonthly = isMonthly
        self.remindDaysBefore = remindDaysBefore
        self.icon = icon
        self.customImage = customImage
    }

    var isPaid: Bool { paidAt != nil }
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

enum PaymentActions {
    static func togglePaid(_ p: Payment, in ctx: ModelContext) {
        if p.isPaid {
            p.paidAt = nil
            Reminders.schedule(p)
            return
        }
        p.paidAt = .now
        Reminders.cancel(p)
        if p.isMonthly && !p.spawnedNext {
            let next = Payment(title: p.title, amount: p.amount,
                               dueDate: Date.nextMonthly(after: p.dueDate, anchorDay: p.anchorDay),
                               isMonthly: true, remindDaysBefore: p.remindDaysBefore,
                               icon: p.icon, customImage: p.customImage)
            next.anchorDay = p.anchorDay
            ctx.insert(next)
            p.spawnedNext = true
            Reminders.schedule(next)
        }
    }

    static func delete(_ p: Payment, in ctx: ModelContext) {
        Reminders.cancel(p)
        ctx.delete(p)
    }
}
