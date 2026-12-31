import Foundation
import SwiftData
import UserNotifications

enum Reminders {
    static let hourKey = "reminderHour"
    static let defaultRemindKey = "defaultRemindDays"
    static let buildRemindKey = "buildRemindDays"

    /// Час напоминаний (по умолчанию 10)
    static var hour: Int {
        let h = UserDefaults.standard.object(forKey: hourKey) as? Int ?? 10
        return min(max(h, 0), 23)
    }

    /// За сколько дней напоминать о новых платежах (по умолчанию за 1 день)
    static var defaultRemindDays: Int {
        UserDefaults.standard.object(forKey: defaultRemindKey) as? Int ?? 1
    }

    /// За сколько дней напоминать, что сборку пора переустановить (-1 — не напоминать)
    static var buildRemindDays: Int {
        UserDefaults.standard.object(forKey: buildRemindKey) as? Int ?? 1
    }

    /// Когда напомнить о сборке: за выбранное число дней и ещё раз в последний день, пока она работает
    static func buildFires(expires: Date, days: Int, hour: Int, now: Date = .now) -> [Date] {
        guard days >= 0 else { return [] }
        let cal = Calendar.current
        return Set([days, 0]).sorted(by: >).compactMap { back in
            guard let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: expires)),
                  let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                  fire > now, fire < expires else { return nil }
            return fire
        }
    }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Пересобирает все уведомления: по 3 ближайших неоплаченных платежа каждого обязательства
    static func refresh(_ ctx: ModelContext) {
        let payments = (try? ctx.fetch(FetchDescriptor<Payment>())) ?? []
        let records = (try? ctx.fetch(FetchDescriptor<PaymentRecord>())) ?? []
        let ledger = Ledger(payments: payments, records: records)

        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let cal = Calendar.current
        for p in payments where p.remindDaysBefore >= 0 {
            for o in ledger.upcomingUnpaid(p, limit: 3) {
                guard let day = cal.date(byAdding: .day, value: -p.remindDaysBefore, to: cal.startOfDay(for: o.date)),
                      let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                      fire > Date() else { continue }

                let content = UNMutableNotificationContent()
                switch p.remindDaysBefore {
                case 0: content.title = "Сегодня платёж"
                case 1: content.title = "Завтра платёж"
                default: content.title = "Платёж через \(p.remindDaysBefore) \(ruDays(p.remindDaysBefore))"
                }
                var body = "\(p.title): \(o.amount.rub), срок \(o.date.dayMonth)"
                if let progress = o.progress { body += "\nПлатёж \(progress)" }
                content.body = body
                // Последний шанс отказаться от подписки, пока не списали
                if let trial = p.trialEnd, cal.isDate(trial, inSameDayAs: o.date) {
                    content.title = p.remindDaysBefore == 0 ? "Сегодня кончается пробный период"
                        : p.remindDaysBefore == 1 ? "Завтра кончится пробный период" : "Скоро кончится пробный период"
                    content.body = "\(p.title): спишут \(o.amount.rub) \(o.date.dayMonth)"
                }
                content.sound = .default

                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: o.id, content: content, trigger: trigger))
            }
        }

        // Сроки возврата долгов
        let people = (try? ctx.fetch(FetchDescriptor<DebtPerson>())) ?? []
        let debtEntries = (try? ctx.fetch(FetchDescriptor<DebtEntry>())) ?? []
        let debts = DebtBook(people: people, entries: debtEntries)
        for p in people {
            let b = debts.balance(of: p)
            guard b != 0, let due = debts.due(of: p),
                  let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: due),
                  fire > Date() else { continue }
            let content = UNMutableNotificationContent()
            content.title = b > 0 ? "Срок возврата долга" : "Сегодня вернуть долг"
            content.body = b > 0 ? "\(p.name): тебе должны \(b.rub)" : "\(p.name): ты должен \((-b).rub)"
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: "debt-\(p.id.uuidString)", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        // Обслуживание машины: за неделю до срока, а если неделя уже идёт — в сам день
        let car = CarBook.load(ctx)
        for item in car.items {
            let state = car.due(item)
            guard !state.isOverdue, let due = state.date else { continue }
            let early = cal.date(byAdding: .day, value: -7, to: due) ?? due
            guard let fire = [early, due]
                .compactMap({ cal.date(bySettingHour: hour, minute: 0, second: 0, of: $0) })
                .first(where: { $0 > Date() }) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Авто: \(item.name)"
            let byCalendar = due == state.calendarDate
            content.body = byCalendar ? "Срок \(due.dayMonth)" : "Пробег подойдёт около \(due.dayMonth)"
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: "car-\(item.id.uuidString)", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        // Сколько отложить в день дохода
        let book = SavingsBook.load(ctx)
        for r in book.reminders {
            guard let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: r.slot.date), fire > Date() else { continue }
            let content = UNMutableNotificationContent()
            content.title = "\(r.slot.name): отложи \(r.amount.rubWhole)"
            content.body = r.parts.map { "\(book.title($0.goalID)): \($0.amount.rubWhole)" }.joined(separator: "\n")
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: "save-\(r.slot.key)", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        // Срок подписи: после него приложение не откроется, пока его не переустановить
        if let expires = SharedStore.buildExpires {
            for fire in buildFires(expires: expires, days: buildRemindDays, hour: hour) {
                let content = UNMutableNotificationContent()
                content.title = "Обнови сборку"
                content.body = "«Платежи» работают до \(expires.dayMonthTime)"
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                center.add(UNNotificationRequest(identifier: "build-\(comps.day ?? 0)", content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
        }

        WidgetSync.update(ctx)
    }
}
