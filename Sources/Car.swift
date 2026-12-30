import Foundation
import SwiftData

/// Машина. Она в приложении одна
@Model
final class Car {
    var id: UUID = UUID()
    var name: String = ""
    var plate: String = ""
    /// 0 — не указан
    var year: Int = 0
    var vin: String = ""
    /// Пробег, введённый вручную, и когда его ввели
    var odometer: Double = 0
    var odometerDate: Date = Date()
    var createdAt: Date = Date()

    init(name: String) { self.name = name }
}

/// Расходник или дело, которое повторяется: масло, колодки, ОСАГО
@Model
final class ServiceItem {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "wrench.and.screwdriver"
    /// Цвет из общей палитры (DebtAvatar.palette)
    var colorIndex: Int = 0
    /// Готовый расходник, из которого создан; пусто — свой
    var preset: String = ""
    /// 0 — по пробегу не считаем
    var everyKm: Double = 0
    /// 0 — по времени не считаем
    var everyMonths: Int = 0
    /// Замена, введённая в версии 2.0 прямо в расходнике; теперь это запись обслуживания (см. migrateStarts)
    var startKm: Double?
    var startDate: Date?
    var createdAt: Date = Date()

    init(name: String, symbol: String, colorIndex: Int, preset: String = "") {
        self.name = name
        self.symbol = symbol
        self.colorIndex = colorIndex
        self.preset = preset
    }
}

/// Одно обслуживание: дата, пробег, что сделали и сколько стоило
@Model
final class ServiceVisit {
    var id: UUID = UUID()
    var date: Date = Date()
    var odometer: Double?
    var amount: Double = 0
    var note: String = ""
    /// Трата в «Расходах», созданная вместе с записью
    var expenseID: UUID?
    /// Строки «id:сумма|название»: название остаётся в книжке, даже если расходник удалили.
    /// До 2.1.6 сумма была одна на всю запись, и строки выглядят как «id|название»
    var worksRaw: String = ""

    init(date: Date, works: [Work]) {
        self.date = date
        self.works = works
    }

    struct Work: Hashable {
        var id: UUID
        var name: String
        /// nil — запись старая, сумма известна только целиком
        var amount: Double?
    }

    var works: [Work] {
        get {
            worksRaw.split(separator: "\n").compactMap { line in
                let parts = line.split(separator: "|", maxSplits: 1)
                guard parts.count == 2 else { return nil }
                let head = parts[0].split(separator: ":", maxSplits: 1)
                guard let first = head.first, let id = UUID(uuidString: String(first)) else { return nil }
                return Work(id: id, name: String(parts[1]), amount: head.count > 1 ? Double(head[1]) : nil)
            }
        }
        set {
            worksRaw = newValue
                .map { w in
                    let sum = w.amount.map { ":\($0)" } ?? ""
                    return w.id.uuidString + sum + "|" + w.name.replacingOccurrences(of: "\n", with: " ")
                }
                .joined(separator: "\n")
        }
    }

    /// Работы с суммами. В старой записи сумма одна на все работы: она стоит у первой
    var priced: [(work: Work, amount: Double)] {
        let list = works
        let known = list.contains { $0.amount != nil }
        return list.enumerated().map { i, w in (w, w.amount ?? (!known && i == 0 ? amount : 0)) }
    }

    /// «Масло в двигателе, масляный фильтр»
    var title: String { Self.list(works.map(\.name)) }

    static func list(_ names: [String]) -> String {
        names.enumerated().map { i, n in
            // Со строчной буквы всё, кроме первого и сокращений вроде ОСАГО
            let abbreviation = n.dropFirst().first?.isUppercase ?? false
            return i == 0 || abbreviation ? n : n.prefix(1).lowercased() + n.dropFirst()
        }.joined(separator: ", ")
    }
}

/// Готовые расходники. Сроки — обычные для легковых машин, их можно поправить
struct ServicePreset: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let colorIndex: Int
    let km: Double
    let months: Int

    static let all: [ServicePreset] = [
        .init(id: "engineOil", name: "Масло в двигателе", symbol: "CarOil", colorIndex: 3, km: 10_000, months: 12),
        .init(id: "gearOil", name: "Масло в АКПП", symbol: "CarGearbox", colorIndex: 3, km: 60_000, months: 48),
        .init(id: "oilFilter", name: "Масляный фильтр", symbol: "CarOilFilter", colorIndex: 3, km: 10_000, months: 12),
        .init(id: "airFilter", name: "Воздушный фильтр", symbol: "CarAirFilter", colorIndex: 0, km: 30_000, months: 24),
        .init(id: "cabinFilter", name: "Салонный фильтр", symbol: "CarCabinFilter", colorIndex: 0, km: 15_000, months: 12),
        .init(id: "sparkPlugs", name: "Свечи зажигания", symbol: "CarSparkPlug", colorIndex: 2, km: 60_000, months: 48),
        .init(id: "coolant", name: "Антифриз", symbol: "CarCoolant", colorIndex: 5, km: 90_000, months: 60),
        .init(id: "steeringFluid", name: "Жидкость ГУР", symbol: "CarSteering", colorIndex: 5, km: 60_000, months: 36),
        .init(id: "brakeFluid", name: "Тормозная жидкость", symbol: "CarBrakeFluid", colorIndex: 4, km: 0, months: 24),
        .init(id: "brakePads", name: "Тормозные колодки", symbol: "CarBrakePads", colorIndex: 4, km: 40_000, months: 0),
        .init(id: "brakeDiscs", name: "Тормозные диски", symbol: "CarBrakeDisc", colorIndex: 4, km: 80_000, months: 0),
        .init(id: "brakeDrums", name: "Тормозные барабаны", symbol: "CarBrakeDrum", colorIndex: 4, km: 100_000, months: 0),
        .init(id: "shocks", name: "Амортизаторы", symbol: "CarShock", colorIndex: 7, km: 80_000, months: 0)
    ]

    /// Значки для своего расходника
    static let icons: [DebtIcon] = [
        ("CarBelt", "Ремень"), ("CarAlternator", "Генератор"), ("CarBattery", "Аккумулятор"),
        ("CarTire", "Шины"), ("CarWiper", "Дворники"),
        ("CarLight", "Фары"), ("CarEngine", "Двигатель"), ("CarExhaust", "Выхлоп"),
        ("CarClutch", "Сцепление"), ("CarStarter", "Стартер"),
        ("CarSuspension", "Подвеска"), ("CarSeat", "Салон"), ("CarOil", "Масло"),
        ("CarGearbox", "Коробка"), ("CarOilFilter", "Фильтр"),
        ("CarAirFilter", "Воздушный фильтр"), ("CarCabinFilter", "Кондиционер"), ("CarSparkPlug", "Свечи"),
        ("CarCoolant", "Радиатор"), ("CarSteering", "Руль"),
        ("CarBrakeFluid", "Тормоза"), ("CarBrakePads", "Колодки"), ("CarBrakeDisc", "Диски"),
        ("CarBrakeDrum", "Барабаны"), ("CarShock", "Амортизаторы"),
        ("wrench.and.screwdriver", "Ремонт"), ("sparkles", "Мойка"), ("shield", "Страховка"),
        ("doc.text", "Документы"), ("key", "Ключи")
    ].map { DebtIcon(id: $0.0, symbol: $0.0, name: $0.1) }

    /// Значок по названию своего расходника. Порядок важен: «ремень генератора» — это ремень
    static func guess(_ name: String) -> String? {
        let n = name.lowercased()
        let keys: [(String, String)] = [
            ("ремен", "CarBelt"), ("ремн", "CarBelt"), ("грм", "CarBelt"), ("ролик", "CarBelt"),
            ("генератор", "CarAlternator"), ("аккум", "CarBattery"), ("акб", "CarBattery"),
            ("шин", "CarTire"), ("колес", "CarTire"), ("колёс", "CarTire"), ("резин", "CarTire"),
            ("дворник", "CarWiper"), ("стекл", "CarWiper"), ("щетк", "CarWiper"), ("щётк", "CarWiper"),
            ("фар", "CarLight"), ("ламп", "CarLight"), ("сцеплен", "CarClutch"), ("стартер", "CarStarter"),
            ("глуш", "CarExhaust"), ("выхлоп", "CarExhaust"), ("катализ", "CarExhaust"),
            ("свеч", "CarSparkPlug"), ("катуш", "CarSparkPlug"), ("салон", "CarCabinFilter"),
            ("кондиц", "CarCabinFilter"), ("возд", "CarAirFilter"), ("фильтр", "CarOilFilter"),
            ("акпп", "CarGearbox"), ("мкпп", "CarGearbox"), ("короб", "CarGearbox"), ("вариат", "CarGearbox"),
            ("редуктор", "CarGearbox"), ("масл", "CarOil"), ("антифриз", "CarCoolant"), ("радиат", "CarCoolant"),
            ("помп", "CarCoolant"), ("термостат", "CarCoolant"), ("гур", "CarSteering"), ("рул", "CarSteering"),
            ("колодк", "CarBrakePads"), ("барабан", "CarBrakeDrum"), ("диск", "CarBrakeDisc"),
            ("тормоз", "CarBrakeFluid"), ("амортиз", "CarShock"), ("стойк", "CarShock"), ("пружин", "CarShock"),
            ("подвес", "CarSuspension"), ("рычаг", "CarSuspension"), ("сайлент", "CarSuspension"),
            ("шаров", "CarSuspension"), ("ступи", "CarSuspension"), ("двигат", "CarEngine"), ("мотор", "CarEngine"),
            ("мойк", "sparkles"), ("осаго", "shield"), ("каско", "shield"), ("страхов", "shield"), ("техосмотр", "doc.text")
        ]
        // Только с начала слова: «шин» не должно находиться в «машине»
        let words = n.split { !$0.isLetter }
        return keys.first { key in words.contains { $0.hasPrefix(key.0) } }?.1
    }

    /// Значки версий до 2.1.6 и чем они стали
    static let oldIcons: [String: String] = [
        "oilcan.fill": "CarOil", "drop.fill": "CarBrakeFluid", "windshield.front.and.wiper": "CarWiper",
        "minus.plus.batteryblock.fill": "CarBattery", "tirepressure": "CarTire", "suspension.shock": "CarShock",
        "pedal.brake.fill": "CarBrakePads", "headlight.low.beam.fill": "CarLight",
        "engine.combustion.fill": "CarEngine", "gearshape.2.fill": "CarBelt", "transmission": "CarGearbox",
        "wind": "CarAirFilter", "fan.fill": "CarCabinFilter", "snowflake": "CarCoolant", "bolt.fill": "CarBattery",
        "carseat.left.fill": "CarSeat", "wrench.fill": "wrench.and.screwdriver", "shield.fill": "shield",
        "doc.text.fill": "doc.text"
    ]
}

/// Сводит машину, заправки и обслуживание
struct CarBook {
    let items: [ServiceItem]
    let visits: [ServiceVisit]
    let odometer: Odometer
    private let last: [UUID: ServiceVisit]

    init(car: Car?, items: [ServiceItem], visits: [ServiceVisit], expenses: [Expense]) {
        self.items = items
        self.visits = visits.sorted { $0.date > $1.date }
        var list: [OdometerReading] = []
        if let car { list.append(.init(date: car.odometerDate, km: car.odometer)) }
        for e in expenses { if let km = e.odometer { list.append(.init(date: e.date, km: km)) } }
        for v in visits { if let km = v.odometer { list.append(.init(date: v.date, km: km)) } }
        odometer = Odometer(list)
        var last: [UUID: ServiceVisit] = [:]
        // От новых к старым: первая встреченная запись — последняя замена
        for v in self.visits { for w in v.works where last[w.id] == nil { last[w.id] = v } }
        self.last = last
    }

    static func load(_ ctx: ModelContext) -> CarBook {
        func all<T: PersistentModel>(_ type: T.Type) -> [T] { (try? ctx.fetch(FetchDescriptor<T>())) ?? [] }
        return CarBook(car: all(Car.self).first, items: all(ServiceItem.self), visits: all(ServiceVisit.self),
                       expenses: all(Expense.self))
    }

    /// Сколько потрачено на обслуживание за всё время
    var total: Double { visits.reduce(0) { $0 + $1.amount } }

    func due(_ item: ServiceItem) -> ServiceDue {
        let visit = last[item.id]
        let date = visit?.date ?? item.createdAt
        // Пробег при замене не записали: берём известный на тот день
        let km = visit.map { $0.odometer ?? odometer.km(at: $0.date) } ?? item.startKm ?? odometer.km(at: date)
        return ServiceDue.make(everyKm: item.everyKm, everyMonths: item.everyMonths, lastKm: km, lastDate: date,
                               odometer: odometer.current, odometerDate: odometer.readings.last?.date,
                               perDay: odometer.perDay)
    }

    /// Сначала просроченное, потом то, что подойдёт раньше. Пробег без скорости езды в дни не перевести:
    /// такие расходники идут первыми, по остатку
    var sorted: [(item: ServiceItem, due: ServiceDue)] {
        func key(_ d: ServiceDue) -> (Int, Date, Double) {
            let date = d.leftKm != nil ? d.mileageDate ?? .distantPast : d.calendarDate ?? .distantFuture
            return (d.isOverdue ? 0 : 1, date, d.leftKm ?? .infinity)
        }
        return items.map { ($0, due($0)) }.sorted { key($0.1) < key($1.1) }
    }

    /// Строка сервисной книжки: одна работа
    struct Row: Identifiable {
        let id: String
        let date: Date
        let km: Double?
        let work: String
        let amount: Double
    }

    var history: [Row] {
        visits.flatMap { v in
            v.priced.map { p in
                Row(id: "\(v.id)\(p.work.id)", date: v.date, km: v.odometer, work: p.work.name, amount: p.amount)
            }
        }
    }
}

extension ServiceDue {
    /// Коротко для списка: "1 202 км", "14 мес.", "пора"
    var short: String {
        if isOverdue { return "пора" }
        if let leftKm { return max(leftKm, 1).km }
        guard let calendarDate else { return "без срока" }
        let days = calendarDate.daysFromToday
        if days <= 0 { return "сегодня" }
        return days < 60 ? "\(days) \(ruDays(days))" : "\(Int((Double(days) / 30.44).rounded())) мес."
    }

    /// Для экрана расходника: подпись, крупное значение и второй срок под полосой
    var detail: (label: String, value: String, note: String) {
        if isOverdue {
            if let leftKm, leftKm <= 0 { return ("Пробег вышел", leftKm > -1 ? "Пора менять" : "\((-leftKm).km) назад", "") }
            return ("Срок вышел", calendarDate?.dayMonthSmart ?? "Пора менять", leftKm.map { "по пробегу ещё \($0.km)" } ?? "")
        }
        if leftKm != nil {
            if let calendarDate { return ("Осталось", short, "или до \(Self.until(calendarDate))") }
            return ("Осталось", short, mileageDate.map { "примерно до \(Self.until($0))" } ?? "")
        }
        guard let calendarDate else { return ("Срок", "Не задан", "") }
        return ("Осталось", short, "до \(Self.until(calendarDate))")
    }

    /// Ближайший год понятен без цифр, дальше точный день не важен: "марта 2028"
    private static func until(_ d: Date) -> String {
        guard d.daysFromToday > 330 else { return d.dayMonth }
        return "\(d.dayMonth.drop { !$0.isLetter }) \(Calendar.current.component(.year, from: d))"
    }
}

extension Double {
    /// 84 320 км
    var km: String { rubWholeNumber + " км" }
}

enum CarActions {
    /// Значки прежних версий меняем на рисунки деталей. Уже новые не трогаем, поэтому повторять можно
    static func migrateIcons(_ ctx: ModelContext) {
        let items = (try? ctx.fetch(FetchDescriptor<ServiceItem>())) ?? []
        for i in items {
            if let preset = ServicePreset.all.first(where: { $0.id == i.preset }) {
                if i.symbol != preset.symbol { i.symbol = preset.symbol }
            } else if let new = ServicePreset.oldIcons[i.symbol] {
                i.symbol = ServicePreset.guess(i.name) ?? new
            }
        }
        if ctx.hasChanges { try? ctx.save() }
    }

    /// В 2.0 последнюю замену вводили в каждом расходнике отдельно. Собираем их в записи обслуживания:
    /// одинаковые дата и пробег — один визит
    static func migrateStarts(_ ctx: ModelContext) {
        let items = ((try? ctx.fetch(FetchDescriptor<ServiceItem>())) ?? []).filter { $0.startDate != nil }
        guard !items.isEmpty else { return }
        let groups = Dictionary(grouping: items) { i in
            "\(Calendar.current.startOfDay(for: i.startDate ?? .now).timeIntervalSince1970)|\(i.startKm ?? 0)"
        }
        for group in groups.values {
            let sorted = group.sorted { $0.createdAt < $1.createdAt }
            let visit = ServiceVisit(date: sorted[0].startDate ?? .now,
                                     works: sorted.map { .init(id: $0.id, name: $0.name) })
            visit.odometer = sorted[0].startKm
            ctx.insert(visit)
            for i in sorted {
                i.startDate = nil
                i.startKm = nil
            }
        }
        try? ctx.save()
    }

    /// Записывает обслуживание вместе с тратой в «Расходах»
    static func save(_ visit: ServiceVisit, isNew: Bool, in ctx: ModelContext) {
        if isNew { ctx.insert(visit) }
        let title = visit.note.isEmpty ? visit.title : "\(visit.title). \(visit.note)"
        if let id = visit.expenseID, let e = expense(id, in: ctx) {
            if visit.amount > 0 {
                e.amount = visit.amount
                e.date = visit.date
                e.note = title
            } else {
                ctx.delete(e)
                visit.expenseID = nil
            }
        } else if visit.amount > 0, visit.expenseID == nil {
            let e = Expense(amount: visit.amount, date: visit.date, category: .carService, note: title)
            ctx.insert(e)
            visit.expenseID = e.id
        }
        try? ctx.save()
        Reminders.refresh(ctx)
    }

    static func delete(_ visit: ServiceVisit, in ctx: ModelContext) {
        if let id = visit.expenseID, let e = expense(id, in: ctx) { ctx.delete(e) }
        ctx.delete(visit)
        try? ctx.save()
        Reminders.refresh(ctx)
    }

    /// Траты остаются в «Расходах»: деньги потрачены
    static func deleteCar(in ctx: ModelContext) {
        func clear<T: PersistentModel>(_ type: T.Type) {
            ((try? ctx.fetch(FetchDescriptor<T>())) ?? []).forEach { ctx.delete($0) }
        }
        clear(Car.self)
        clear(ServiceItem.self)
        clear(ServiceVisit.self)
        try? ctx.save()
        Reminders.refresh(ctx)
    }

    private static func expense(_ id: UUID, in ctx: ModelContext) -> Expense? {
        try? ctx.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.id == id })).first
    }
}
