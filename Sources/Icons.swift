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
    case groceries, transport, cafe, health, fun, clothes, home, gifts, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .groceries: "Продукты"
        case .transport: "Транспорт"
        case .cafe: "Кафе"
        case .health: "Здоровье"
        case .fun: "Развлечения"
        case .clothes: "Одежда"
        case .home: "Дом"
        case .gifts: "Подарки"
        case .other: "Другое"
        }
    }

    var symbol: String {
        switch self {
        case .groceries: "cart.fill"
        case .transport: "bus.fill"
        case .cafe: "cup.and.saucer.fill"
        case .health: "cross.case.fill"
        case .fun: "theatermasks.fill"
        case .clothes: "tshirt.fill"
        case .home: "house.fill"
        case .gifts: "gift.fill"
        case .other: "ellipsis"
        }
    }

    var color: Color {
        switch self {
        case .groceries: .orange
        case .transport: .blue
        case .cafe: .purple
        case .health: .red
        case .fun: .pink
        case .clothes: .teal
        case .home: .yellow
        case .gifts: .mint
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

extension Payment {
    var bank: Bank? {
        icon.hasPrefix("bank:") ? Banks.byId(String(icon.dropFirst(5))) : nil
    }
}

// MARK: - Фон

struct AppBackground: View {
    var body: some View {
        ZStack {
            Color(hex: 0x0A0E1C)
            Circle().fill(Color(hex: 0x2D6BFF)).frame(width: 340).blur(radius: 100)
                .offset(x: -140, y: -320).opacity(0.6)
            Circle().fill(Color(hex: 0x8B3DFF)).frame(width: 300).blur(radius: 100)
                .offset(x: 160, y: 20).opacity(0.5)
            Circle().fill(Color(hex: 0x00B3A4)).frame(width: 280).blur(radius: 100)
                .offset(x: -60, y: 380).opacity(0.45)
        }
        .ignoresSafeArea()
    }
}

/// Сетка выбора значков внутри Form
struct PickerGrid<Item: Identifiable, Tile: View>: View {
    let items: [Item]
    let isSelected: (Item) -> Bool
    let label: (Item) -> String
    let tile: (Item) -> Tile
    let onPick: (Item) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 14) {
            ForEach(items) { item in
                Button { onPick(item) } label: {
                    VStack(spacing: 5) {
                        tile(item)
                            .overlay {
                                if isSelected(item) {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(Color.white, lineWidth: 2.5)
                                        .padding(-4)
                                }
                            }
                        Text(label(item))
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
    }
}
