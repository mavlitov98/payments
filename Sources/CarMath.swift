import Foundation

/// Расчёты по машине на простых числах, без базы: их можно проверить отдельно от приложения

/// Показание одометра на дату
struct OdometerReading: Equatable {
    var date: Date
    var km: Double
}

/// Все известные показания: заправки, обслуживание и пробег, введённый вручную
struct Odometer {
    let readings: [OdometerReading]

    init(_ list: [OdometerReading]) {
        readings = list.filter { $0.km > 0 }.sorted { $0.date == $1.date ? $0.km < $1.km : $0.date < $1.date }
    }

    /// Нынешний пробег: последнее по дате показание
    var current: Double? { readings.last?.km }

    /// Пробег на дату. Между двумя показаниями считаем, что ездили ровно; раньше первого — неизвестен
    func km(at date: Date) -> Double? {
        guard let before = readings.last(where: { $0.date <= date }) else { return nil }
        guard let after = readings.first(where: { $0.date > date }) else { return before.km }
        let part = date.timeIntervalSince(before.date) / after.date.timeIntervalSince(before.date)
        return before.km + (after.km - before.km) * part
    }

    /// Сколько машина проезжает в день. Смотрим последние три месяца, а если записей мало, то всё, что есть.
    /// nil — записей пока недостаточно
    var perDay: Double? {
        guard let last = readings.last else { return nil }
        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -90, to: last.date) ?? last.date
        let old = cal.date(byAdding: .day, value: -400, to: last.date) ?? last.date
        let base = readings.last { $0.date <= from && $0.date >= old } ?? readings.first { $0.date > from }
        guard let base else { return nil }
        let days = last.date.timeIntervalSince(base.date) / 86400
        let km = last.km - base.km
        guard days >= 7, km > 0 else { return nil }
        return km / days
    }

    /// Проехали за промежуток. Если на его границе пробег не записывали, километры между
    /// соседними записями делим по дням: `approx` — число примерное
    func driven(from start: Date, to end: Date) -> (km: Double, approx: Bool)? {
        guard let last = readings.last, last.date > start,
              let first = readings.first, first.date < end else { return nil }
        let a = max(start, first.date), b = min(end, last.date)
        guard let from = km(at: a), let to = km(at: b), to > from else { return nil }
        func far(_ d: Date) -> Bool { !readings.contains { abs($0.date.timeIntervalSince(d)) < 3 * 86400 } }
        return (to - from, far(a) || far(b))
    }
}

/// Когда пора менять расходник
struct ServiceDue: Equatable {
    /// Сколько км осталось; меньше нуля — перекатали. nil — по пробегу не считаем
    var leftKm: Double?
    /// День, когда срок выйдет по календарю
    var calendarDate: Date?
    /// Когда набежит пробег при нынешней езде
    var mileageDate: Date?
    /// 0…1 — сколько срока уже прошло; nil — срока нет
    var progress: Double?
    var isOverdue: Bool

    /// Что наступит раньше
    var date: Date? { [calendarDate, mileageDate].compactMap { $0 }.min() }

    static func make(everyKm: Double, everyMonths: Int, lastKm: Double?, lastDate: Date,
                     odometer: Double?, odometerDate: Date? = nil, perDay: Double?, now: Date = .now) -> ServiceDue {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var out = ServiceDue(isOverdue: false)
        var parts: [Double] = []

        if everyKm > 0, let lastKm, let odometer {
            let left = lastKm + everyKm - odometer
            out.leftKm = left
            parts.append((odometer - lastKm) / everyKm)
            if left <= 0 {
                out.isOverdue = true
                out.mileageDate = today
            } else if let perDay, perDay > 0 {
                let days = Int(min((left / perDay).rounded(.up), 3650))
                // Считаем от дня, когда записали пробег: с тех пор машина тоже ездила
                let day = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: odometerDate ?? now))
                out.mileageDate = day.map { max($0, today) }
            }
        }
        if everyMonths > 0, let end = cal.date(byAdding: .month, value: everyMonths, to: lastDate) {
            out.calendarDate = end
            let total = end.timeIntervalSince(lastDate)
            if total > 0 { parts.append(now.timeIntervalSince(lastDate) / total) }
            if cal.startOfDay(for: end) < today { out.isOverdue = true }
        }
        out.progress = parts.max().map { min(max($0, 0), 1) }
        return out
    }
}
