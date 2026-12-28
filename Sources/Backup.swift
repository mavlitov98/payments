import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Резервная копия всех данных в один JSON-файл
struct BackupFile: Codable {
    var version = 1
    var createdAt = Date()
    var payments: [PaymentDTO] = []
    var records: [RecordDTO] = []
    var incomes: [IncomeDTO] = []
    var expenses: [ExpenseDTO] = []
    var people: [PersonDTO] = []
    var debts: [DebtDTO] = []
    /// nil — копия сделана до появления накоплений
    var goals: [GoalDTO]?
    var goalEntries: [GoalEntryDTO]?
    var settings = SettingsDTO()

    struct PaymentDTO: Codable {
        var id: UUID, title: String, amount: Double, dueDate: Date, anchorDay: Int, isMonthly: Bool
        var endDate: Date?, remindDaysBefore: Int, icon: String, customImage: Data?, createdAt: Date
        var pinnedIncomeID: UUID?, interestRate: Double, balanceOverride: Double?, balanceAtPaidCount: Int
        var isYearly: Bool?
    }
    struct RecordDTO: Codable { var id: UUID, paymentID: UUID, period: Int, amount: Double, paidAt: Date }
    struct IncomeDTO: Codable { var id: UUID, name: String, day: Int, amount: Double, reserve: Double, createdAt: Date, onceDate: Date? }
    struct ExpenseDTO: Codable { var id: UUID, amount: Double, date: Date, categoryRaw: String, note: String }
    struct PersonDTO: Codable { var id: UUID, name: String, isObject: Bool, createdAt: Date, icon: String?, colorIndex: Int? }
    struct DebtDTO: Codable {
        var id: UUID, personID: UUID, amount: Double, gave: Bool, isReturn: Bool, date: Date, note: String
        var dueDate: Date?, attachment: Data?, attachmentIsPDF: Bool
    }
    struct GoalDTO: Codable {
        var id: UUID, title: String, target: Double, link: String, photo: Data?, priority: Int
        var deadline: Date?, createdAt: Date, closedAt: Date?
        var isFixed: Bool?, fixedAmount: Double?
    }
    struct GoalEntryDTO: Codable {
        var id: UUID, goalID: UUID, amount: Double, date: Date, isInitial: Bool, slotKey: String
        var isExtra: Bool?
    }
    struct SettingsDTO: Codable {
        var theme: String?
        /// Свои темы и фото для них: имя файла → JPEG
        var customThemes: [AppTheme]?
        var themePhotos: [String: Data]?
        var balance: Bool?
        var reminderHour: Int?
        var defaultRemindDays: Int?
        var savingsShare: Double?
    }
}

enum Backup {
    static let lastBackupKey = "lastBackup"

    private static func all<T: PersistentModel>(_ ctx: ModelContext, _ type: T.Type) -> [T] {
        (try? ctx.fetch(FetchDescriptor<T>())) ?? []
    }

    /// Нечего сохранять: ни одной записи
    static func isEmpty(_ ctx: ModelContext) -> Bool {
        func none<T: PersistentModel>(_ type: T.Type) -> Bool {
            (try? ctx.fetchCount(FetchDescriptor<T>())) ?? 0 == 0
        }
        return none(Payment.self) && none(Income.self) && none(Expense.self) && none(DebtPerson.self) && none(Goal.self)
    }

    static func make(_ ctx: ModelContext) throws -> Data {
        var f = BackupFile()
        f.payments = all(ctx, Payment.self).map {
            .init(id: $0.id, title: $0.title, amount: $0.amount, dueDate: $0.dueDate, anchorDay: $0.anchorDay,
                  isMonthly: $0.isMonthly, endDate: $0.endDate, remindDaysBefore: $0.remindDaysBefore,
                  icon: $0.icon, customImage: $0.customImage, createdAt: $0.createdAt,
                  pinnedIncomeID: $0.pinnedIncomeID, interestRate: $0.interestRate,
                  balanceOverride: $0.balanceOverride, balanceAtPaidCount: $0.balanceAtPaidCount,
                  isYearly: $0.isYearly)
        }
        f.records = all(ctx, PaymentRecord.self).map {
            .init(id: $0.id, paymentID: $0.paymentID, period: $0.period, amount: $0.amount, paidAt: $0.paidAt)
        }
        f.incomes = all(ctx, Income.self).map {
            .init(id: $0.id, name: $0.name, day: $0.day, amount: $0.amount, reserve: $0.reserve, createdAt: $0.createdAt,
                  onceDate: $0.onceDate)
        }
        f.expenses = all(ctx, Expense.self).map {
            .init(id: $0.id, amount: $0.amount, date: $0.date, categoryRaw: $0.categoryRaw, note: $0.note)
        }
        f.people = all(ctx, DebtPerson.self).map {
            .init(id: $0.id, name: $0.name, isObject: $0.isObject, createdAt: $0.createdAt, icon: $0.icon, colorIndex: $0.colorIndex)
        }
        f.debts = all(ctx, DebtEntry.self).map {
            .init(id: $0.id, personID: $0.personID, amount: $0.amount, gave: $0.gave, isReturn: $0.isReturn,
                  date: $0.date, note: $0.note, dueDate: $0.dueDate, attachment: $0.attachment,
                  attachmentIsPDF: $0.attachmentIsPDF)
        }
        f.goals = all(ctx, Goal.self).map {
            .init(id: $0.id, title: $0.title, target: $0.target, link: $0.link, photo: $0.photo,
                  priority: $0.priorityRaw, deadline: $0.deadline, createdAt: $0.createdAt, closedAt: $0.closedAt,
                  isFixed: $0.isFixed, fixedAmount: $0.fixedAmount)
        }
        f.goalEntries = all(ctx, GoalEntry.self).map {
            .init(id: $0.id, goalID: $0.goalID, amount: $0.amount, date: $0.date,
                  isInitial: $0.isInitial, slotKey: $0.slotKey, isExtra: $0.isExtra)
        }
        let d = UserDefaults.standard
        let themes = AppTheme.custom
        let photos = themes.compactMap(\.photo).reduce(into: [String: Data]()) { $0[$1] = ThemePhotos.data($1) }
        f.settings = .init(theme: d.string(forKey: AppTheme.storageKey),
                           customThemes: themes,
                           themePhotos: photos.isEmpty ? nil : photos,
                           balance: d.object(forKey: "balanceLoad") as? Bool,
                           reminderHour: d.object(forKey: Reminders.hourKey) as? Int,
                           defaultRemindDays: d.object(forKey: Reminders.defaultRemindKey) as? Int,
                           savingsShare: d.object(forKey: SavingsBook.shareKey) as? Double)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(f)
    }

    enum RestoreError: LocalizedError {
        case unreadable
        var errorDescription: String? { "Это не резервная копия «Платежей» или файл повреждён." }
    }

    /// Заменяет все данные содержимым копии
    static func restore(_ data: Data, in ctx: ModelContext) throws -> String {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let f = try? dec.decode(BackupFile.self, from: data) else { throw RestoreError.unreadable }

        try ctx.delete(model: Payment.self)
        try ctx.delete(model: PaymentRecord.self)
        try ctx.delete(model: Income.self)
        try ctx.delete(model: Expense.self)
        try ctx.delete(model: DebtPerson.self)
        try ctx.delete(model: DebtEntry.self)
        try ctx.delete(model: Goal.self)
        try ctx.delete(model: GoalEntry.self)

        for x in f.payments {
            let p = Payment(title: x.title, amount: x.amount, dueDate: x.dueDate, isMonthly: x.isMonthly,
                            endDate: x.endDate, remindDaysBefore: x.remindDaysBefore, icon: x.icon,
                            customImage: x.customImage)
            p.id = x.id
            p.dueDate = x.dueDate
            p.anchorDay = x.anchorDay
            p.isYearly = x.isYearly ?? false
            p.createdAt = x.createdAt
            p.pinnedIncomeID = x.pinnedIncomeID
            p.interestRate = x.interestRate
            p.balanceOverride = x.balanceOverride
            p.balanceAtPaidCount = x.balanceAtPaidCount
            ctx.insert(p)
        }
        for x in f.records {
            let r = PaymentRecord(paymentID: x.paymentID, period: x.period, amount: x.amount)
            r.id = x.id
            r.paidAt = x.paidAt
            ctx.insert(r)
        }
        for x in f.incomes {
            let i = Income(name: x.name, day: x.day, amount: x.amount, onceDate: x.onceDate)
            i.id = x.id
            i.reserve = x.reserve
            i.createdAt = x.createdAt
            ctx.insert(i)
        }
        for x in f.expenses {
            let e = Expense(amount: x.amount, date: x.date, category: ExpenseCategory(rawValue: x.categoryRaw) ?? .other,
                            note: x.note)
            e.id = x.id
            e.categoryRaw = x.categoryRaw
            ctx.insert(e)
        }
        for x in f.people {
            let p = DebtPerson(name: x.name, isObject: x.isObject)
            p.id = x.id
            p.createdAt = x.createdAt
            p.icon = x.icon ?? ""
            p.colorIndex = x.colorIndex ?? -1
            ctx.insert(p)
        }
        for x in f.debts {
            let e = DebtEntry(personID: x.personID, amount: x.amount, gave: x.gave, isReturn: x.isReturn,
                              date: x.date, note: x.note)
            e.id = x.id
            e.dueDate = x.dueDate
            e.attachment = x.attachment
            e.attachmentIsPDF = x.attachmentIsPDF
            ctx.insert(e)
        }
        for x in f.goals ?? [] {
            let g = Goal(title: x.title, target: x.target)
            g.id = x.id
            g.link = x.link
            g.photo = x.photo
            g.priorityRaw = x.priority
            g.deadline = x.deadline
            g.createdAt = x.createdAt
            g.closedAt = x.closedAt
            g.isFixed = x.isFixed ?? false
            g.fixedAmount = x.fixedAmount ?? 0
            ctx.insert(g)
        }
        for x in f.goalEntries ?? [] {
            let e = GoalEntry(goalID: x.goalID, amount: x.amount, date: x.date, isInitial: x.isInitial, slotKey: x.slotKey,
                              isExtra: x.isExtra ?? false)
            e.id = x.id
            ctx.insert(e)
        }
        try ctx.save()

        let d = UserDefaults.standard
        let s = f.settings
        for (name, data) in s.themePhotos ?? [:] { ThemePhotos.write(data, name: name) }
        if let v = s.theme { AppTheme.select(v) }
        // В копиях прошлых версий своих тем нет: тогда оставляем те, что в приложении
        AppTheme.replaceCustom(s.customThemes ?? AppTheme.custom)
        if let v = s.balance { d.set(v, forKey: "balanceLoad") }
        if let v = s.reminderHour { d.set(v, forKey: Reminders.hourKey) }
        if let v = s.defaultRemindDays { d.set(v, forKey: Reminders.defaultRemindKey) }
        if let v = s.savingsShare { d.set(v, forKey: SavingsBook.shareKey) }
        Reminders.refresh(ctx)

        let date = f.createdAt.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "ru_RU")))
        return "Восстановлено из копии от \(date): платежей \(f.payments.count), расходов \(f.expenses.count), записей о долгах \(f.debts.count), целей \(f.goals?.count ?? 0)."
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
