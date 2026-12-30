import Foundation

/// Подбирает значок платежа по названию: «Ипотека Сбер» → логотип банка, «ОСАГО» → страховка
enum IconGuess {
    private static let banks: [(id: String, keys: [String])] = [
        ("sber", ["сбер"]), ("tbank", ["т-банк", "тбанк", "т банк", "тиньк"]), ("vtb", ["втб"]),
        ("alfa", ["альфа"]), ("gazprom", ["газпром"]), ("yandex", ["яндекс банк", "яндекс.банк"]),
        ("ozon", ["озон", "ozon"]), ("wb", ["wb банк", "вайлдберриз банк"]), ("raif", ["райф"]),
        ("sovcom", ["совком", "халва"]), ("rosbank", ["росбанк"]), ("pochta", ["почта банк"]),
        ("mts", ["мтс банк"]), ("psb", ["псб"]), ("rshb", ["россельхоз", "рсхб"]), ("home", ["хоум"]),
        ("otp", ["отп"]), ("renins", ["ренессанс"]), ("uralsib", ["уралсиб"]), ("mkb", ["мкб"]),
        ("akbars", ["ак барс"]), ("domrf", ["дом.рф"]), ("rsb", ["русский стандарт"]), ("rncb", ["рнкб"])
    ]

    /// Порядок важен: «страховка машины» — страховка, а не авто
    private static let categories: [(id: String, keys: [String])] = [
        ("insurance", ["осаго", "каско", "страх", "дмс"]),
        ("card", ["кредитка", "кредитная карт", "кредитную карт"]),
        ("installment", ["рассроч", "сплит", "долями"]),
        ("taxes", ["налог", "пошлин"]),
        ("subscription", ["подпис", "яндекс", "музык", "кино", "иви", "окко", "youtube", "spotify",
                          "netflix", "icloud", "telegram", "vpn", "chatgpt", "claude", "boosty", "patreon"]),
        ("home", ["ипотек", "квартир", "аренд", "жиль"]),
        ("utilities", ["жкх", "жку", "коммунал", "свет", "электр", "газ", "вода", "воду", "отоплен", "капремонт"]),
        ("internet", ["интернет", "wi-fi", "wifi", "ростелеком", "дом.ру"]),
        ("phone", ["связь", "телефон", "мобильн", "мтс", "билайн", "мегафон", "теле2", "tele2", "т2", "yota"]),
        ("credit", ["кредит", "займ", "заем"]),
        ("car", ["машин", "авто", "гараж", "парков"])
    ]

    /// Категории расходов. Порядок важен: «корм коту» — животные, а не еда
    private static let expenses: [(id: String, keys: [String])] = [
        ("delivery", ["доставка", "самокат", "яндекс еда", "яндекс лавка", "купер", "суши", "пицц", "ролл"]),
        ("groceries", ["продукт", "магнит", "пятероч", "перекрест", "вкусвилл", "лента", "ашан", "дикси", "хлеб",
                       "молоко", "мясо", "овощ", "фрукт", "супермаркет"]),
        ("coffee", ["кофе", "капучино", "латте"]),
        ("cafe", ["кафе", "обед", "ужин", "завтрак", "ресторан", "бургер", "столов", "шаурм", "бар"]),
        ("taxi", ["такси", "убер", "uber"]),
        ("fuel", ["бензин", "азс", "заправ", "дизель", "лукойл"]),
        ("parking", ["парков"]),
        ("fines", ["штраф"]),
        ("carService", ["автосервис", "шиномонтаж", "масло", "мойка", "запчаст"]),
        ("transport", ["метро", "автобус", "трамва", "электрич", "проезд", "маршрутк"]),
        ("marketplace", ["озон", "ozon", "wb", "вб", "wildberries", "вайлдберриз", "али", "яндекс маркет", "мегамаркет"]),
        ("pharmacy", ["аптек", "лекарств", "таблет", "витамин"]),
        ("health", ["врач", "стомат", "анализ", "клиник", "зуб"]),
        ("clothes", ["одежд", "обувь", "куртк", "кроссов", "джинс", "футболк"]),
        ("beauty", ["стрижк", "барбер", "парикмахер", "маникюр", "космет", "салон"]),
        ("sport", ["спорт", "фитнес", "бассейн", "тренаж", "абонемент"]),
        ("subscriptions", ["подпис", "netflix", "spotify", "youtube", "яндекс плюс", "icloud"]),
        ("games", ["игра", "игры", "steam", "playstation"]),
        ("fun", ["кино", "концерт", "театр", "боулинг", "билет"]),
        ("books", ["книг"]),
        ("pets", ["корм", "ветеринар", "кот", "собак"]),
        ("kids", ["детск", "игрушк", "подгузник", "садик"]),
        ("gifts", ["подар", "цвет", "букет"]),
        ("hotels", ["отель", "гостиниц", "хостел"]),
        ("travel", ["самолет", "поезд", "путешеств", "отпуск"]),
        ("education", ["курс", "учеб", "репетитор"]),
        ("phone", ["связь", "мтс", "билайн", "мегафон", "теле2"]),
        ("household", ["бытов", "порошок", "химия"]),
        ("repair", ["ремонт", "инструмент", "леруа"]),
        ("electronics", ["техник", "ноутбук", "наушник", "зарядк", "днс"]),
        ("home", ["мебел", "икеа", "посуд"]),
        ("transfers", ["перевод", "перевел"])
    ]

    /// Категория расхода по комментарию: «обед» → cafe; nil — не похоже ни на что
    static func expense(for note: String) -> String? { find(note, in: expenses) }

    /// "bank:sber", "cat:home" или nil, если название ни на что не похоже.
    /// Ключ ищется с начала слова, чтобы «свет» не находился внутри «рассвет».
    static func icon(for title: String) -> String? {
        if let bank = find(title, in: banks) { return "bank:" + bank }
        return find(title, in: categories).map { "cat:" + $0 }
    }

    /// «Т-Банк Pro», «Boosty», «VPN» — похоже на подписку
    static func isSubscription(_ title: String) -> Bool {
        if find(title, in: categories) == "subscription" { return true }
        let words = title.lowercased().split { !$0.isLetter }.map(String.init)
        return words.contains { ["pro", "premium", "plus", "премиум", "плюс"].contains($0) }
    }

    private static func find(_ title: String, in list: [(id: String, keys: [String])]) -> String? {
        let text = " " + title.lowercased().replacingOccurrences(of: "ё", with: "е")
            .components(separatedBy: CharacterSet(charactersIn: " ,()«»\"/")).filter { !$0.isEmpty }
            .joined(separator: " ")
        return list.first { $0.keys.contains { text.contains(" " + $0) } }?.id
    }

    /// Частые категории: сначала те, что встречаются чаще, затем из запасного списка, пока не наберётся count.
    /// `must` обязательно попадает в набор
    static func frequent<T: Hashable>(_ used: [T], fallback: [T], must: T, count: Int) -> [T] {
        var counts: [T: Int] = [:]
        var order: [T] = []
        for x in used {
            if counts[x] == nil { order.append(x) }
            counts[x, default: 0] += 1
        }
        let position = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        var out = order.sorted { a, b in
            counts[a]! != counts[b]! ? counts[a]! > counts[b]! : position[a]! < position[b]!
        }
        for x in fallback where !out.contains(x) { out.append(x) }
        out = Array(out.prefix(count))
        if !out.contains(must), !out.isEmpty { out[out.count - 1] = must }
        return out
    }
}
