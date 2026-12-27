import Foundation
import SwiftData
import SwiftUI
import UIKit

/// Человек или объект, с которым ведётся учёт долгов
@Model
final class DebtPerson {
    var id: UUID = UUID()
    var name: String = ""
    /// Объект (ремонт, бригада, мебель), а не человек — другая иконка
    var isObject: Bool = false
    var createdAt: Date = Date()
    /// Значок из DebtIcon.all ("" — по умолчанию: буква или дом для старых объектов)
    var icon: String = ""
    /// Индекс цвета в DebtAvatar.palette, −1 — по имени
    var colorIndex: Int = -1

    init(name: String, isObject: Bool = false) {
        self.name = name
        self.isObject = isObject
    }
}

/// Одна запись: дал или взял деньги
@Model
final class DebtEntry {
    var id: UUID = UUID()
    var personID: UUID = UUID()
    /// Всегда положительная
    var amount: Double = 0
    /// true — я дал (мне должны больше или мой долг меньше), false — я взял
    var gave: Bool = true
    /// Возврат существующего долга, а не новый долг
    var isReturn: Bool = false
    var date: Date = Date()
    var note: String = ""
    /// Срок возврата (для нового долга)
    var dueDate: Date?
    @Attribute(.externalStorage) var attachment: Data?
    var attachmentIsPDF: Bool = false

    init(personID: UUID, amount: Double, gave: Bool, isReturn: Bool, date: Date, note: String) {
        self.personID = personID
        self.amount = amount
        self.gave = gave
        self.isReturn = isReturn
        self.date = date
        self.note = note
    }

    /// Вклад в баланс: плюс — мне должны больше
    var signed: Double { gave ? amount : -amount }

    var title: String {
        switch (gave, isReturn) {
        case (true, false): "Ты дал"
        case (true, true): "Ты вернул"
        case (false, false): "Ты взял"
        case (false, true): "Тебе вернули"
        }
    }

    /// Название действия с учётом того, кто сейчас кому должен
    static func actionTitle(gave: Bool, balance b: Double) -> String {
        if isReturn(gave: gave, balanceBefore: b) { return gave ? "Я вернул" : "Мне вернули" }
        if b == 0 { return gave ? "Дать в долг" : "Взять в долг" }
        return gave ? "Дать ещё" : "Взять ещё"
    }

    /// Возврат, если запись уменьшает существующий долг
    static func isReturn(gave: Bool, balanceBefore b: Double) -> Bool {
        (b > 0.5 && !gave) || (b < -0.5 && gave)
    }
}

/// Сводка по всем людям
struct DebtBook {
    let people: [DebtPerson]
    private let byPerson: [UUID: [DebtEntry]]

    init(people: [DebtPerson], entries: [DebtEntry]) {
        self.people = people
        byPerson = Dictionary(grouping: entries, by: \.personID)
            .mapValues { $0.sorted { $0.date > $1.date } }
    }

    /// Записи человека, новые сверху
    func entries(of p: DebtPerson) -> [DebtEntry] { byPerson[p.id] ?? [] }

    /// Плюс — человек должен мне, минус — я должен
    func balance(of p: DebtPerson) -> Double {
        let b = entries(of: p).reduce(0) { $0 + $1.signed }
        return abs(b) < 0.5 ? 0 : b
    }

    /// Срок возврата текущего долга (из последней записи нового долга в ту же сторону)
    func due(of p: DebtPerson) -> Date? {
        let b = balance(of: p)
        guard b != 0 else { return nil }
        return entries(of: p).first { !$0.isReturn && $0.dueDate != nil && $0.gave == (b > 0) }?.dueDate
    }

    func lastDate(of p: DebtPerson) -> Date? { entries(of: p).first?.date }

    /// Остаток долга после каждой записи
    func runningBalance(of p: DebtPerson) -> [UUID: Double] {
        var b = 0.0
        var out: [UUID: Double] = [:]
        for e in entries(of: p).reversed() {
            b += e.signed
            out[e.id] = b
        }
        return out
    }

    /// Текст выписки для мессенджера
    func statement(of p: DebtPerson) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd.MM.yyyy"
        var lines = ["\(p.name), по моим записям:"]
        for e in entries(of: p).reversed() {
            let what: String
            switch (e.gave, e.isReturn) {
            case (true, false): what = "я дал"
            case (true, true): what = "я вернул"
            case (false, false): what = "я взял"
            case (false, true): what = "мне вернули"
            }
            var line = "\(f.string(from: e.date)): \(what) \(e.amount.rub)"
            if !e.note.isEmpty { line += ", \(e.note)" }
            lines.append(line)
        }
        let b = balance(of: p)
        lines.append("")
        if b > 0 {
            lines.append("Итого ты должен мне \(b.rub)")
        } else if b < 0 {
            lines.append("Итого я должен тебе \((-b).rub)")
        } else {
            lines.append("Итого мы в расчёте")
        }
        return lines.joined(separator: "\n")
    }
}

enum DebtActions {
    static func delete(_ p: DebtPerson, in ctx: ModelContext) {
        let id = p.id
        let list = (try? ctx.fetch(FetchDescriptor<DebtEntry>(predicate: #Predicate { $0.personID == id }))) ?? []
        list.forEach(ctx.delete)
        ctx.delete(p)
        try? ctx.save()
        Reminders.refresh(ctx)
    }

    /// Запись на весь остаток: долг закрыт
    static func settle(_ p: DebtPerson, balance: Double, in ctx: ModelContext) {
        guard balance != 0 else { return }
        // мне должны (+) → мне вернули (взял); я должен (−) → я вернул (дал)
        let e = DebtEntry(personID: p.id, amount: abs(balance), gave: balance < 0, isReturn: true,
                          date: .now, note: "долг закрыт")
        ctx.insert(e)
        try? ctx.save()
        Reminders.refresh(ctx)
    }
}

/// Сжимаем фото чека: до 1600 px по длинной стороне, JPEG
func compressedPhoto(_ image: UIImage) -> Data? {
    let maxSide: CGFloat = 1600
    let scale = min(1, maxSide / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let out = UIGraphicsImageRenderer(size: size, format: format).image { context in
        // У PNG без фона прозрачные места делаем белыми: JPEG прозрачности не хранит
        UIColor.white.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        image.draw(in: CGRect(origin: .zero, size: size))
    }
    return out.jpegData(compressionQuality: 0.75)
}
