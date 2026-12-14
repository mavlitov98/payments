import Foundation
import SwiftData
import UserNotifications

enum Reminders {
    static let hour = 10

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
                content.sound = .default

                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: o.id, content: content, trigger: trigger))
            }
        }
    }
}
