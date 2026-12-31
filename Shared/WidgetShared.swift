import Foundation
import SwiftUI

/// Общие данные приложения и виджетов.
/// Приложение пишет снимок в общий контейнер App Group, виджеты его читают.
/// Отметки «оплачено» из виджета копятся в очереди и применяются приложением при открытии.
enum SharedStore {
    static let fallbackGroup = "group.app.payments.widgets"
    static let widgetKind = "PaymentsWidgets"

    /// Профиль подписи, с которым установлена сборка
    private static let profile: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url),
           let start = data.range(of: Data("<?xml".utf8)),
           let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
           let plist = try? PropertyListSerialization.propertyList(
               from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any]
        else { return nil }
        return plist
    }()

    /// До какого момента iOS разрешает запускать эту сборку (7 дней у бесплатного Apple ID)
    static var buildExpires: Date? { profile?["ExpirationDate"] as? Date }

    /// ID группы берём из профиля подписи: при переподписи его могут заменить
    static let groupID: String = {
        if let ent = profile?["Entitlements"] as? [String: Any],
           let groups = ent["com.apple.security.application-groups"] as? [String],
           let first = groups.first {
            return first
        }
        return fallbackGroup
    }()

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    private static var snapshotURL: URL? { container?.appendingPathComponent("widget.json") }
    private static var pendingURL: URL? { container?.appendingPathComponent("pending.json") }

    static func loadSnapshot() -> WidgetSnapshot? {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func save(_ s: WidgetSnapshot) {
        guard let url = snapshotURL, let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func loadPending() -> [PendingPaid] {
        guard let url = pendingURL, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([PendingPaid].self, from: data)) ?? []
    }

    static func savePending(_ list: [PendingPaid]) {
        guard let url = pendingURL else { return }
        if list.isEmpty {
            try? FileManager.default.removeItem(at: url)
        } else if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: groupID) }

    /// Месяц, выбранный стрелками в большом виджете (yyyymm, 0 — текущий)
    static var shownPeriod: Int {
        get { defaults?.integer(forKey: "upcomingPeriod") ?? 0 }
        set { defaults?.set(newValue, forKey: "upcomingPeriod") }
    }

    /// Отметка из виджета: в очередь и сразу в снимок, чтобы виджет перерисовался
    static func markPaid(_ occurrenceID: String) {
        guard var s = loadSnapshot(),
              let i = s.payments.firstIndex(where: { $0.id == occurrenceID }),
              !s.payments[i].paid else { return }
        s.payments[i].paid = true
        save(s)
        let p = s.payments[i]
        var pending = loadPending()
        if !pending.contains(where: { $0.occurrenceID == occurrenceID }) {
            pending.append(PendingPaid(occurrenceID: p.id, paymentID: p.paymentID, period: p.period, amount: p.amount))
            savePending(pending)
        }
    }
}

/// Месяц как число yyyymm
enum WPeriod {
    static func of(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month], from: d)
        return (c.year ?? 2000) * 100 + (c.month ?? 1)
    }

    static func add(_ p: Int, _ n: Int) -> Int {
        let t = (p / 100) * 12 + (p % 100 - 1) + n
        return (t / 12) * 100 + t % 12 + 1
    }

    static func start(_ p: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: p / 100, month: p % 100, day: 1)) ?? .now
    }
}

struct PendingPaid: Codable, Hashable {
    var occurrenceID: String
    var paymentID: UUID
    var period: Int
    var amount: Double
}

/// Значок: логотип банка, а если его нет — буква или символ категории на цветной плашке
struct WBadge: Codable, Hashable {
    var letter: String?
    var symbol: String?
    var color: UInt32
    var darkText: Bool = false
    /// ID банка: логотип bank_<id>.png
    var bank: String?
}

struct WPayment: Codable, Hashable, Identifiable {
    var id: String
    var paymentID: UUID
    var period: Int
    var title: String
    var subtitle: String
    var badge: WBadge
    var amount: Double
    var date: Date
    var paid: Bool
    var overdue: Bool
    /// «Зарплата 10 декабря», «Просрочено», «Предстоящие»
    var group: String
}

struct WIncome: Codable, Hashable {
    var title: String
    var date: Date
    var free: Double
}

struct WPerson: Codable, Hashable {
    var name: String
    var letter: String
    var color: UInt32
    /// Плюс: должны тебе, минус: должен ты
    var balance: Double
    var due: Date?
}

struct WCategory: Codable, Hashable {
    var raw: String
    var title: String
    var symbol: String
    var color: UInt32
    var sum: Double
}

struct WCredit: Codable, Hashable {
    var title: String
    var badge: WBadge
    var balance: Double
    var monthly: Double
    var paidCount: Int
    var totalCount: Int
    var end: Date?
}

struct WLook: Codable, Hashable {
    var bg: UInt32
    var glow: UInt32
    var glow2: UInt32
    var accent: UInt32
    /// Текст на кнопке цвета темы белый; nil — снимок прошлой версии
    var lightText: Bool?
}

struct WidgetSnapshot: Codable {
    var updated: Date = .now
    var theme: String = "black"
    /// Цвета темы; nil — снимок прошлой версии
    var look: WLook?
    /// Месяц yyyymm, к которому относятся суммы
    var period: Int = 0
    var hasIncomes = false
    var payments: [WPayment] = []
    var incomes: [WIncome] = []
    var people: [WPerson] = []
    var expMonth: Double = 0
    /// Траты по дням: дата начала дня → сумма (последние 7 дней)
    var expDays: [Date: Double] = [:]
    var expSplit: [WCategory] = []
    var quick: [WCategory] = []
    var credits: [WCredit] = []

    static let empty = WidgetSnapshot()
}

// MARK: - Тема

/// Цвета темы для виджетов
struct WTheme {
    let bg: UInt32
    let glows: [(UInt32, Double)]
    let accent: UInt32
    var lightText = false

    static func of(_ snap: WidgetSnapshot?) -> WTheme {
        guard let l = snap?.look else {
            return WTheme(bg: 0x1C1C1E, glows: [], accent: 0x0A84FF, lightText: true)
        }
        return WTheme(bg: l.bg, glows: l.glow == l.bg ? [] : [(l.glow, 0.75), (l.glow2, 0.75)], accent: l.accent,
                      lightText: l.lightText ?? false)
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

// MARK: - Ссылки в приложение

enum DeepLink {
    static let scheme = "payments"

    static let payments = URL(string: "payments://payments")!
    static let credits = URL(string: "payments://credits")!
    static let debts = URL(string: "payments://debts")!
    static let expenses = URL(string: "payments://expenses")!
    static let give = URL(string: "payments://debt/give")!
    static let take = URL(string: "payments://debt/take")!

    static func newExpense(_ category: String? = nil) -> URL {
        URL(string: "payments://expense/new" + (category.map { "?cat=\($0)" } ?? ""))!
    }
}
