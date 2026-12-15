import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Банки

struct Bank: Identifiable, Hashable {
    let id: String
    let name: String
    let letter: String
    let color: UInt32
    var dark: Bool = false   // тёмный текст на светлом фоне

    /// Логотип: Resources/BankLogos/bank_<id>.png (если положить — будет использован)
    var logo: UIImage? { UIImage(named: "bank_\(id)") }
}

enum Banks {
    static let all: [Bank] = [
        Bank(id: "sber", name: "Сбербанк", letter: "С", color: 0x21A038),
        Bank(id: "tbank", name: "Т-Банк", letter: "Т", color: 0xFFDD2D, dark: true),
        Bank(id: "vtb", name: "ВТБ", letter: "ВТБ", color: 0x0A2896),
        Bank(id: "alfa", name: "Альфа-Банк", letter: "А", color: 0xEF3124),
        Bank(id: "gazprom", name: "Газпромбанк", letter: "Г", color: 0x02458C),
        Bank(id: "yandex", name: "Яндекс Банк", letter: "Я", color: 0xFC3F1D),
        Bank(id: "ozon", name: "Ozon Банк", letter: "O", color: 0x005BFF),
        Bank(id: "wb", name: "WB Банк", letter: "W", color: 0xA73AFD),
        Bank(id: "raif", name: "Райффайзен", letter: "R", color: 0xFFF200, dark: true),
        Bank(id: "sovcom", name: "Совкомбанк", letter: "С", color: 0x004A9C),
        Bank(id: "rosbank", name: "Росбанк", letter: "Р", color: 0xE4002B),
        Bank(id: "pochta", name: "Почта Банк", letter: "П", color: 0x0F3D91),
        Bank(id: "mts", name: "МТС Банк", letter: "М", color: 0xE30611),
        Bank(id: "psb", name: "ПСБ", letter: "ПСБ", color: 0xF26F21),
        Bank(id: "rshb", name: "Россельхозбанк", letter: "Р", color: 0x007A3D),
        Bank(id: "home", name: "Хоум Банк", letter: "Х", color: 0xE4002B),
        Bank(id: "otp", name: "ОТП Банк", letter: "О", color: 0x52AE30),
        Bank(id: "renins", name: "Ренессанс", letter: "Р", color: 0x6A2C91),
        Bank(id: "uralsib", name: "Уралсиб", letter: "У", color: 0x1E3C78),
        Bank(id: "mkb", name: "МКБ", letter: "МКБ", color: 0xD2232A),
        Bank(id: "akbars", name: "Ак Барс", letter: "А", color: 0x00A651),
        Bank(id: "bspb", name: "Банк «Санкт-Петербург»", letter: "СП", color: 0xE30613),
        Bank(id: "domrf", name: "ДОМ.РФ", letter: "Д", color: 0x1E2B5C),
        Bank(id: "rsb", name: "Русский Стандарт", letter: "РС", color: 0x111111),
        Bank(id: "rncb", name: "РНКБ", letter: "Р", color: 0x0065B3),
        Bank(id: "tochka", name: "Точка", letter: "Т", color: 0x7B3FE4),
        Bank(id: "zenit", name: "Зенит", letter: "З", color: 0x00A3A6),
        Bank(id: "expobank", name: "Экспобанк", letter: "Э", color: 0xC8102E),
    ]

    static func byId(_ id: String) -> Bank? { all.first { $0.id == id } }
}

// MARK: - Категории платежей

enum PaymentCategory: String, CaseIterable, Identifiable {
    case home, utilities, internet, phone, car, credit, card, installment, subscription, insurance, taxes, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Жильё"
        case .utilities: "ЖКХ"
        case .internet: "Интернет"
        case .phone: "Связь"
        case .car: "Авто"
        case .credit: "Кредит"
        case .card: "Кредитка"
        case .installment: "Рассрочка"
        case .subscription: "Подписки"
        case .insurance: "Страховка"
        case .taxes: "Налоги"
        case .other: "Другое"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .utilities: "bolt.fill"
        case .internet: "wifi"
        case .phone: "iphone"
        case .car: "car.fill"
        case .credit: "banknote.fill"
        case .card: "creditcard.fill"
        case .installment: "bag.fill"
        case .subscription: "play.rectangle.fill"
        case .insurance: "shield.fill"
        case .taxes: "building.columns.fill"
        case .other: "ellipsis"
        }
    }

    var color: Color {
        switch self {
        case .home: .orange
        case .utilities: .yellow
        case .internet: .teal
        case .phone: .purple
        case .car: .blue
        case .credit: .green
        case .card: .indigo
        case .installment: .pink
        case .subscription: .red
        case .insurance: .cyan
        case .taxes: .gray
        case .other: .gray
        }
    }
}

// MARK: - Категории расходов

enum ExpenseCategory: String, CaseIterable, Identifiable {
    case groceries, cafe, delivery, transport, taxi, fuel, marketplace, clothes, home, electronics, health, beauty, sport, fun, subscriptions, hobby, travel, education, kids, pets, gifts, transfers, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .groceries: "Продукты"
        case .cafe: "Кафе"
        case .delivery: "Доставка еды"
        case .transport: "Транспорт"
        case .taxi: "Такси"
        case .fuel: "Бензин"
        case .marketplace: "Маркетплейсы"
        case .clothes: "Одежда"
        case .home: "Дом"
        case .electronics: "Техника"
        case .health: "Здоровье"
        case .beauty: "Красота"
        case .sport: "Спорт"
        case .fun: "Развлечения"
        case .subscriptions: "Подписки"
        case .hobby: "Хобби"
        case .travel: "Путешествия"
        case .education: "Обучение"
        case .kids: "Дети"
        case .pets: "Животные"
        case .gifts: "Подарки"
        case .transfers: "Переводы"
        case .other: "Другое"
        }
    }

    var symbol: String {
        switch self {
        case .groceries: "cart.fill"
        case .cafe: "cup.and.saucer.fill"
        case .delivery: "takeoutbag.and.cup.and.straw.fill"
        case .transport: "bus.fill"
        case .taxi: "car.side.fill"
        case .fuel: "fuelpump.fill"
        case .marketplace: "shippingbox.fill"
        case .clothes: "tshirt.fill"
        case .home: "house.fill"
        case .electronics: "desktopcomputer"
        case .health: "cross.case.fill"
        case .beauty: "sparkles"
        case .sport: "dumbbell.fill"
        case .fun: "theatermasks.fill"
        case .subscriptions: "play.rectangle.fill"
        case .hobby: "paintpalette.fill"
        case .travel: "airplane"
        case .education: "book.fill"
        case .kids: "figure.and.child.holdinghands"
        case .pets: "pawprint.fill"
        case .gifts: "gift.fill"
        case .transfers: "arrow.left.arrow.right"
        case .other: "ellipsis"
        }
    }

    var color: Color {
        switch self {
        case .groceries: .orange
        case .cafe: .purple
        case .delivery: Color(hex: 0xFF7A45)
        case .transport: .blue
        case .taxi: Color(hex: 0xFFC83D)
        case .fuel: Color(hex: 0x4FC3F7)
        case .marketplace: Color(hex: 0xC86BFA)
        case .clothes: .teal
        case .home: .yellow
        case .electronics: Color(hex: 0x8E9CFF)
        case .health: .red
        case .beauty: Color(hex: 0xFF8DC7)
        case .sport: Color(hex: 0x5BE07F)
        case .fun: .pink
        case .subscriptions: Color(hex: 0xFF5A5F)
        case .hobby: Color(hex: 0xFFB86B)
        case .travel: Color(hex: 0x3DD6D0)
        case .education: Color(hex: 0x7FAEFF)
        case .kids: Color(hex: 0xFFD166)
        case .pets: Color(hex: 0xC9A27E)
        case .gifts: .mint
        case .transfers: Color(hex: 0x9AA4B2)
        case .other: .gray
        }
    }
}

// MARK: - Плитки-значки

struct SymbolTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            color.opacity(0.22)
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct BankTile: View {
    let bank: Bank
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let logo = bank.logo {
                Image(uiImage: logo).resizable().scaledToFill()
            } else {
                ZStack {
                    Color(hex: bank.color)
                    Text(bank.letter)
                        .font(.system(size: size * (bank.letter.count > 1 ? 0.27 : 0.46), weight: .bold))
                        .foregroundStyle(bank.dark ? Color.black : Color.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

/// Значок платежа по строке icon: "bank:sber", "cat:home", "custom"
struct PaymentIcon: View {
    let icon: String
    var image: Data? = nil
    var size: CGFloat = 40

    var body: some View {
        if icon == "custom", let image, let ui = UIImage(data: image) {
            Image(uiImage: ui).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
        } else if icon.hasPrefix("bank:"), let bank = Banks.byId(String(icon.dropFirst(5))) {
            BankTile(bank: bank, size: size)
        } else {
            let cat = PaymentCategory(rawValue: String(icon.dropFirst(4))) ?? .other
            SymbolTile(symbol: cat.symbol, color: cat.color, size: size)
        }
    }
}


// MARK: - Фон

struct AppBackground: View {
    var theme: AppTheme = .current

    var body: some View {
        let g = theme.glows
        ZStack {
            theme.background
            if g.count == 3 {
                Circle().fill(g[0].color).frame(width: 340).blur(radius: 100)
                    .offset(x: -140, y: -320).opacity(g[0].opacity)
                Circle().fill(g[1].color).frame(width: 300).blur(radius: 100)
                    .offset(x: 160, y: 20).opacity(g[1].opacity)
                Circle().fill(g[2].color).frame(width: 280).blur(radius: 100)
                    .offset(x: -60, y: 380).opacity(g[2].opacity)
            }
        }
        .ignoresSafeArea()
    }
}
