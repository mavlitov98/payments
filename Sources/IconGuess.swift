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
                          "netflix", "icloud", "telegram", "vpn", "chatgpt"]),
        ("home", ["ипотек", "квартир", "аренд", "жиль"]),
        ("utilities", ["жкх", "жку", "коммунал", "свет", "электр", "газ", "вода", "воду", "отоплен", "капремонт"]),
        ("internet", ["интернет", "wi-fi", "wifi", "ростелеком", "дом.ру"]),
        ("phone", ["связь", "телефон", "мобильн", "мтс", "билайн", "мегафон", "теле2", "tele2", "т2", "yota"]),
        ("credit", ["кредит", "займ", "заем"]),
        ("car", ["машин", "авто", "гараж", "парков"])
    ]

    /// "bank:sber", "cat:home" или nil, если название ни на что не похоже.
    /// Ключ ищется с начала слова, чтобы «свет» не находился внутри «рассвет».
    static func icon(for title: String) -> String? {
        let text = " " + title.lowercased().replacingOccurrences(of: "ё", with: "е")
            .components(separatedBy: CharacterSet(charactersIn: " ,()«»\"/")).filter { !$0.isEmpty }
            .joined(separator: " ")
        func hit(_ keys: [String]) -> Bool { keys.contains { text.contains(" " + $0) } }
        if let bank = banks.first(where: { hit($0.keys) }) { return "bank:" + bank.id }
        if let category = categories.first(where: { hit($0.keys) }) { return "cat:" + category.id }
        return nil
    }
}
