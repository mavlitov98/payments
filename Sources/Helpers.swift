import Foundation

private let ru = Locale(identifier: "ru_RU")

extension Double {
    /// 8 900 ₽ / 1 250,50 ₽
    var rub: String {
        formatted(.currency(code: "RUB").locale(ru).precision(.fractionLength(0...2)))
    }
}

extension Double {
    /// 87 087 ₽ — без копеек
    var rubWhole: String {
        formatted(.currency(code: "RUB").locale(ru).precision(.fractionLength(0)))
    }

    /// 87 087 — без знака рубля
    var rubWholeNumber: String {
        formatted(.number.locale(ru).precision(.fractionLength(0)))
    }
}

func ruDays(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "день" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "дня" }
    return "дней"
}

/// Парсинг суммы из текстового поля: "8 900,50" → 8900.5
func parseAmount(_ s: String) -> Double? {
    let cleaned = s.replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: "\u{00A0}", with: "")
        .replacingOccurrences(of: "\u{202F}", with: "")
        .replacingOccurrences(of: ",", with: ".")
    guard let v = Double(cleaned), v > 0 else { return nil }
    return v
}

func amountText(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",")
}

extension Date {
    var noon: Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: self) ?? self
    }

    var startOfMonth: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self)) ?? self
    }

    func addingMonths(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: n, to: self) ?? self
    }

    static func nextMonthly(after d: Date, anchorDay: Int) -> Date {
        let cal = Calendar.current
        let m = d.startOfMonth.addingMonths(1)
        let days = cal.range(of: .day, in: .month, for: m)?.count ?? 28
        var c = cal.dateComponents([.year, .month], from: m)
        c.day = min(anchorDay, days)
        c.hour = 12
        return cal.date(from: c) ?? d
    }

    /// "декабре" — для «В декабре трат нет»
    var monthPrepositional: String {
        let names = ["январе", "феврале", "марте", "апреле", "мае", "июне",
                     "июле", "августе", "сентябре", "октябре", "ноябре", "декабре"]
        return names[Calendar.current.component(.month, from: self) - 1]
    }

    /// "Декабрь", без года
    var monthName: String {
        monthTitle.components(separatedBy: " ").first ?? monthTitle
    }

    /// "Декабрь 2026"
    var monthTitle: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLL yyyy"
        let s = f.string(from: self)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// "25 декабря"
    var dayMonth: String {
        formatted(.dateTime.day().month(.wide).locale(ru))
    }

    /// "7 января, 14:20"
    var dayMonthTime: String {
        dayMonth + ", " + formatted(.dateTime.hour().minute().locale(ru))
    }

    /// "25 декабря", а для другого года "25 декабря 2027"
    var dayMonthSmart: String {
        let cal = Calendar.current
        return cal.isDate(self, equalTo: .now, toGranularity: .year)
            ? dayMonth : dayMonth + " \(cal.component(.year, from: self))"
    }

    /// "Сегодня", "Вчера", "Завтра" или дата
    var dayNear: String {
        switch daysFromToday {
        case 0: "Сегодня"
        case -1: "Вчера"
        case 1: "Завтра"
        default: dayMonthSmart
        }
    }

    /// "25 дек"
    var dayMonthShort: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "d MMM"
        return f.string(from: self).replacingOccurrences(of: ".", with: "")
    }

    var daysFromToday: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: self)).day ?? 0
    }

    /// "сегодня", "завтра", "через 4 дня", "просрочен на 2 дня"
    var dueText: String {
        let d = daysFromToday
        if d < 0 { return "просрочен на \(-d) \(ruDays(-d))" }
        if d == 0 { return "сегодня" }
        if d == 1 { return "завтра" }
        return "через \(d) \(ruDays(d))"
    }

    /// Заголовок дня в списке расходов
    var dayHeader: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Сегодня" }
        if cal.isDateInYesterday(self) { return "Вчера" }
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "d MMMM, EE"
        return f.string(from: self)
    }
}

func ruPayments(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "платёж" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "платежа" }
    return "платежей"
}

func ruYears(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "год" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "года" }
    return "лет"
}

/// 51 → "4 года 3 мес.", 12 → "1 год", 7 → "7 мес."
func termText(_ months: Int) -> String {
    let y = months / 12, m = months % 12
    if y == 0 { return "\(m) мес." }
    if m == 0 { return "\(y) \(ruYears(y))" }
    return "\(y) \(ruYears(y)) \(m) мес."
}

/// "12,5" → 12.5; допускает 0
func parseNumber(_ s: String) -> Double? {
    let cleaned = s.replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: "\u{00A0}", with: "")
        .replacingOccurrences(of: "\u{202F}", with: "")
        .replacingOccurrences(of: ",", with: ".")
    guard let v = Double(cleaned), v >= 0 else { return nil }
    return v
}

func percentText(_ v: Double) -> String {
    v.formatted(.number.locale(Locale(identifier: "ru_RU")).precision(.fractionLength(0...2))) + "%"
}
