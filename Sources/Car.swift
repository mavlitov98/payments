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
    var symbol: String = "wrench.fill"
    /// Цвет из общей палитры (DebtAvatar.palette)
    var colorIndex: Int = 0
    /// Готовый расходник, из которого создан; пусто — свой
    var preset: String = ""
    /// 0 — по пробегу не считаем
    var everyKm: Double = 0
    /// 0 — по времени не считаем
    var everyMonths: Int = 0
    /// Последняя замена до того, как начали вести учёт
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
    /// Строки «id|название»: название остаётся в книжке, даже если расходник удалили
    var worksRaw: String = ""

    init(date: Date, works: [Work]) {
        self.date = date
        self.works = works
    }

    struct Work: Hashable {
        var id: UUID
        var name: String
    }

    var works: [Work] {
        get {
            worksRaw.split(separator: "\n").compactMap { line in
                let parts = line.split(separator: "|", maxSplits: 1)
                guard parts.count == 2, let id = UUID(uuidString: String(parts[0])) else { return nil }
                return Work(id: id, name: String(parts[1]))
            }
        }
        set {
            worksRaw = newValue
                .map { "\($0.id.uuidString)|\($0.name.replacingOccurrences(of: "\n", with: " "))" }
                .joined(separator: "\n")
        }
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

    static let own = "own"

    static let all: [ServicePreset] = [
        .init(id: "engineOil", name: "Масло в двигателе", symbol: "oilcan.fill", colorIndex: 3, km: 10_000, months: 12),
        .init(id: "gearOil", name: "Масло в АКПП", symbol: "transmission", colorIndex: 3, km: 60_000, months: 48),
        .init(id: "oilFilter", name: "Масляный фильтр", symbol: "cylinder.split.1x2.fill", colorIndex: 3, km: 10_000, months: 12),
        .init(id: "airFilter", name: "Воздушный фильтр", symbol: "air.purifier.fill", colorIndex: 0, km: 30_000, months: 24),
        .init(id: "cabinFilter", name: "Салонный фильтр", symbol: "wind", colorIndex: 0, km: 15_000, months: 12),
        .init(id: "sparkPlugs", name: "Свечи зажигания", symbol: "bolt.fill", colorIndex: 2, km: 60_000, months: 48),
        .init(id: "coolant", name: "Антифриз", symbol: "snowflake", colorIndex: 5, km: 90_000, months: 60),
        .init(id: "steeringFluid", name: "Жидкость ГУР", symbol: "steeringwheel", colorIndex: 5, km: 60_000, months: 36),
        .init(id: "brakeFluid", name: "Тормозная жидкость", symbol: "drop.fill", colorIndex: 4, km: 0, months: 24),
        .init(id: "brakePads", name: "Тормозные колодки", symbol: "pedal.brake.fill", colorIndex: 4, km: 40_000, months: 0),
        .init(id: "brakeDiscs", name: "Тормозные диски", symbol: "circle.circle.fill", colorIndex: 4, km: 80_000, months: 0),
        .init(id: "brakeDrums", name: "Тормозные барабаны", symbol: "record.circle.fill", colorIndex: 4, km: 100_000, months: 0),
        .init(id: "shocks", name: "Амортизаторы", symbol: "suspension.shock", colorIndex: 7, km: 80_000, months: 0),
        .init(id: own, name: "Свой", symbol: "plus", colorIndex: 0, km: 0, months: 0)
    ]

    /// Значки для своего расходника
    static let icons: [DebtIcon] = [
        ("wrench.fill", "Ремонт"), ("oilcan.fill", "Масло"), ("drop.fill", "Жидкость"),
        ("windshield.front.and.wiper", "Дворники"), ("minus.plus.batteryblock.fill", "Аккумулятор"),
        ("tirepressure", "Шины"), ("suspension.shock", "Подвеска"), ("pedal.brake.fill", "Тормоза"),
        ("headlight.low.beam.fill", "Фары"), ("engine.combustion.fill", "Двигатель"),
        ("gearshape.2.fill", "Ремень"), ("transmission", "Коробка"), ("wind", "Воздух"),
        ("fan.fill", "Кондиционер"), ("snowflake", "Холод"), ("bolt.fill", "Электрика"),
        ("carseat.left.fill", "Салон"), ("sparkles", "Мойка"), ("shield.fill", "Страховка"),
        ("doc.text.fill", "Документы")
    ].map { DebtIcon(id: $0.0, symbol: $0.0, name: $0.1) }
}

/// Сводит машину, заправки и обслуживание
struct CarBook {
    let items: [ServiceItem]
    let visits: [ServiceVisit]
    let odometer: Odometer
    private let last: [UUID: ServiceVisit]

    static let categories: Set<ExpenseCategory> = [.fuel, .carService, .parking, .fines]

    init(car: Car?, items: [ServiceItem], visits: [ServiceVisit], expenses: [Expense]) {
        self.items = items
        self.visits = visits.sorted { $0.date > $1.date }
        var list: [OdometerReading] = []
        if let car { list.append(.init(date: car.odometerDate, km: car.odometer)) }
        for e in expenses { if let km = e.odometer { list.append(.init(date: e.date, km: km)) } }
        for v in visits { if let km = v.odometer { list.append(.init(date: v.date, km: km)) } }
        for i in items { if let km = i.startKm, let d = i.startDate { list.append(.init(date: d, km: km)) } }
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

    func lastVisit(_ item: ServiceItem) -> ServiceVisit? { last[item.id] }

    func due(_ item: ServiceItem) -> ServiceDue {
        let visit = last[item.id]
        let date = visit?.date ?? item.startDate ?? item.createdAt
        // Пробег при замене не записали: берём известный на тот день
        let km = visit.map { $0.odometer ?? odometer.km(at: $0.date) } ?? item.startKm ?? odometer.km(at: date)
        return ServiceDue.make(everyKm: item.everyKm, everyMonths: item.everyMonths, lastKm: km, lastDate: date,
                               odometer: odometer.current, perDay: odometer.perDay)
    }

    /// Сначала то, что подойдёт раньше
    var sorted: [(item: ServiceItem, due: ServiceDue)] {
        items.map { ($0, due($0)) }.sorted { a, b in
            if a.1.isOverdue != b.1.isOverdue { return a.1.isOverdue }
            let x = a.1.date ?? .distantFuture, y = b.1.date ?? .distantFuture
            return x == y ? (a.1.progress ?? 0) > (b.1.progress ?? 0) : x < y
        }
    }

    /// Строка книжки: обслуживание или замена, сделанная до начала учёта
    struct Row: Identifiable {
        let id: UUID
        let date: Date
        let km: Double?
        let works: String
        let amount: Double
    }

    var history: [Row] {
        let visitRows = visits.map {
            Row(id: $0.id, date: $0.date, km: $0.odometer, works: $0.title, amount: $0.amount)
        }
        let startRows = items.compactMap { i in
            i.startDate.map { Row(id: i.id, date: $0, km: i.startKm, works: i.name, amount: 0) }
        }
        return (visitRows + startRows).sorted { $0.date > $1.date }
    }
}

extension ServiceDue {
    /// "через 2 680 км, около 12 марта", "до 14 мая", "пора, 320 км назад"
    var text: String {
        if isOverdue {
            if let leftKm, leftKm <= 0 { return leftKm > -1 ? "пора менять" : "пора, \((-leftKm).km) назад" }
            return "пора, срок был \(calendarDate?.dayMonthSmart ?? "раньше")"
        }
        if let leftKm {
            if let mileageDate {
                if let calendarDate, calendarDate < mileageDate { return "до \(calendarDate.dayMonthSmart)" }
                return "через \(leftKm.km), около \(mileageDate.dayMonthSmart)"
            }
            if let calendarDate { return "через \(leftKm.km) или до \(calendarDate.dayMonthSmart)" }
            return "через \(leftKm.km)"
        }
        return calendarDate.map { "до \($0.dayMonthSmart)" } ?? "без срока"
    }
}

extension Double {
    /// 84 320 км
    var km: String { rubWholeNumber + " км" }
}

enum CarActions {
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
