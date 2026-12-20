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
        case .phone: "phone.fill"
        case .car: "car.fill"
        case .credit: "rublesign.circle.fill"
        case .card: "creditcard.fill"
        case .installment: "calendar.badge.clock"
        case .subscription: "repeat.circle.fill"
        case .insurance: "checkmark.shield.fill"
        case .taxes: "building.columns.fill"
        case .other: "square.grid.2x2.fill"
        }
    }

    var color: Color {
        switch self {
        case .home: Tint.orange
        case .utilities: Tint.amber
        case .internet: Tint.cyan
        case .phone: Tint.violet
        case .car: Tint.blue
        case .credit: Tint.green
        case .card: Tint.indigo
        case .installment: Tint.pink
        case .subscription: Tint.red
        case .insurance: Tint.teal
        case .taxes: Tint.slate
        case .other: Tint.graphite
        }
    }
}

// MARK: - Категории расходов

enum ExpenseCategory: String, CaseIterable, Identifiable {
    case groceries, cafe, coffee, delivery, transport, taxi, fuel, parking, carService, marketplace, clothes, home, household, repair, electronics, phone, health, pharmacy, beauty, sport, fun, games, books, subscriptions, hobby, travel, hotels, education, kids, pets, gifts, fines, transfers, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .groceries: "Продукты"
        case .cafe: "Кафе"
        case .coffee: "Кофе"
        case .delivery: "Доставка еды"
        case .transport: "Транспорт"
        case .taxi: "Такси"
        case .fuel: "Бензин"
        case .parking: "Парковка"
        case .carService: "Автосервис"
        case .marketplace: "Маркетплейсы"
        case .clothes: "Одежда"
        case .home: "Дом"
        case .household: "Бытовое"
        case .repair: "Ремонт"
        case .electronics: "Техника"
        case .phone: "Связь"
        case .health: "Здоровье"
        case .pharmacy: "Аптека"
        case .beauty: "Красота"
        case .sport: "Спорт"
        case .fun: "Развлечения"
        case .games: "Игры"
        case .books: "Книги"
        case .subscriptions: "Подписки"
        case .hobby: "Хобби"
        case .travel: "Путешествия"
        case .hotels: "Отели"
        case .education: "Обучение"
        case .kids: "Дети"
        case .pets: "Животные"
        case .gifts: "Подарки"
        case .fines: "Штрафы"
        case .transfers: "Переводы"
        case .other: "Другое"
        }
    }

    var symbol: String {
        switch self {
        case .groceries: "basket.fill"
        case .cafe: "cup.and.saucer.fill"
        case .coffee: "mug.fill"
        case .delivery: "takeoutbag.and.cup.and.straw.fill"
        case .transport: "tram.fill"
        case .taxi: "car.side.fill"
        case .fuel: "fuelpump.fill"
        case .parking: "parkingsign.circle.fill"
        case .carService: "wrench.and.screwdriver.fill"
        case .marketplace: "shippingbox.fill"
        case .clothes: "tshirt.fill"
        case .home: "sofa.fill"
        case .household: "bubbles.and.sparkles.fill"
        case .repair: "hammer.fill"
        case .electronics: "laptopcomputer"
        case .phone: "phone.fill"
        case .health: "cross.case.fill"
        case .pharmacy: "pills.fill"
        case .beauty: "sparkles"
        case .sport: "dumbbell.fill"
        case .fun: "ticket.fill"
        case .games: "gamecontroller.fill"
        case .books: "books.vertical.fill"
        case .subscriptions: "repeat.circle.fill"
        case .hobby: "paintpalette.fill"
        case .travel: "airplane"
        case .hotels: "bed.double.fill"
        case .education: "graduationcap.fill"
        case .kids: "figure.and.child.holdinghands"
        case .pets: "pawprint.fill"
        case .gifts: "gift.fill"
        case .fines: "exclamationmark.triangle.fill"
        case .transfers: "arrow.left.arrow.right"
        case .other: "square.grid.2x2.fill"
        }
    }

    var color: Color {
        switch self {
        case .groceries: Tint.lime
        case .cafe: Tint.coral
        case .coffee: Tint.latte
        case .delivery: Tint.orange
        case .transport: Tint.blue
        case .taxi: Tint.amber
        case .fuel: Tint.sky
        case .parking: Tint.ocean
        case .carService: Tint.steel
        case .marketplace: Tint.violet
        case .clothes: Tint.teal
        case .home: Tint.gold
        case .household: Tint.ice
        case .repair: Tint.tangerine
        case .electronics: Tint.indigo
        case .phone: Tint.violet
        case .health: Tint.red
        case .pharmacy: Tint.berry
        case .beauty: Tint.pink
        case .sport: Tint.green
        case .fun: Tint.magenta
        case .games: Tint.lavender
        case .books: Tint.olive
        case .subscriptions: Tint.rose
        case .hobby: Tint.peach
        case .travel: Tint.aqua
        case .hotels: Tint.plum
        case .education: Tint.azure
        case .kids: Tint.sun
        case .pets: Tint.brown
        case .gifts: Tint.mint
        case .fines: Tint.amber
        case .transfers: Tint.slate
        case .other: Tint.graphite
        }
    }
}

// MARK: - Палитра значков

/// Светлые сочные оттенки: читаются цветным глифом на тёмном стекле
enum Tint {
    static let orange = Color(hex: 0xFFB547), amber = Color(hex: 0xFFD95A), cyan = Color(hex: 0x6FD8FF)
    static let violet = Color(hex: 0xC99BFF), blue = Color(hex: 0x6EA8FF), green = Color(hex: 0x5EE38A)
    static let indigo = Color(hex: 0xA2A4FF), pink = Color(hex: 0xFF8DC4), red = Color(hex: 0xFF8080)
    static let teal = Color(hex: 0x55E6CF), slate = Color(hex: 0xB3BED0), graphite = Color(hex: 0x9AA0AE)
    static let lime = Color(hex: 0xC9F36E), coral = Color(hex: 0xFFA07A), sky = Color(hex: 0x7FD3FF)
    static let gold = Color(hex: 0xFFCF70), magenta = Color(hex: 0xF08CFF), rose = Color(hex: 0xFF8A9A)
    static let peach = Color(hex: 0xFFC08A), aqua = Color(hex: 0x6BF0E4), azure = Color(hex: 0x8FB8FF)
    static let sun = Color(hex: 0xFFE27A), brown = Color(hex: 0xE0B48A), mint = Color(hex: 0x7FF0C0)
    static let latte = Color(hex: 0xD9B99B), ocean = Color(hex: 0x5FB4FF), steel = Color(hex: 0x9FB6CC)
    static let ice = Color(hex: 0xA8E8FF), tangerine = Color(hex: 0xFF9A4D), berry = Color(hex: 0xFF7FB0)
    static let lavender = Color(hex: 0xB8A6FF), olive = Color(hex: 0xC6D98A), plum = Color(hex: 0xE09BE8)
}

// MARK: - Плитки-значки (стекло)

/// Стеклянная подложка: светлый градиент, лёгкий оттенок цвета, блик-рамка и тень
struct GlassTileBackground<S: InsettableShape>: View {
    let shape: S
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            shape.fill(LinearGradient(colors: [.white.opacity(0.15), .white.opacity(0.04)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.fill(color.opacity(0.07))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.07)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
    }
}

/// Прогрев символов категорий при запуске: первая загрузка SF Symbols идёт не в момент открытия окна
enum SymbolWarmup {
    static func run() {
        let names = Set(ExpenseCategory.allCases.map(\.symbol) + PaymentCategory.allCases.map(\.symbol))
        Task.detached(priority: .utility) {
            let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
            for n in names { _ = UIImage(systemName: n, withConfiguration: config) }
        }
    }
}

/// Цветной глиф со свечением
struct GlowGlyph: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.6), radius: size * 0.11)
    }
}

struct SymbolTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            GlassTileBackground(shape: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous),
                                color: color, size: size)
            GlowGlyph(symbol: symbol, color: color, size: size)
        }
        .frame(width: size, height: size)
        // Плитка рисуется одним слоем через Metal: свечение глифа не пересчитывается
        // отдельным проходом на каждой из десятков плиток (иначе окно категорий открывалось с фризом)
        .drawingGroup()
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
