import Foundation
import UserNotifications

enum Reminders {
    static let hour = 10

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func schedule(_ p: Payment) {
        let center = UNUserNotificationCenter.current()
        let id = p.id.uuidString
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard !p.isPaid, p.remindDaysBefore >= 0 else { return }

        let cal = Calendar.current
        guard let day = cal.date(byAdding: .day, value: -p.remindDaysBefore, to: cal.startOfDay(for: p.dueDate)),
              let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day),
              fire > Date() else { return }

        let content = UNMutableNotificationContent()
        switch p.remindDaysBefore {
        case 0: content.title = "Сегодня платёж"
        case 1: content.title = "Завтра платёж"
        default: content.title = "Платёж через \(p.remindDaysBefore) \(ruDays(p.remindDaysBefore))"
        }
        content.body = "\(p.title) — \(p.amount.rub)\nСрок: \(p.dueDate.dayMonth)"
        content.sound = .default

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel(_ p: Payment) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [p.id.uuidString])
    }
}
