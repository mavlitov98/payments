import Foundation

/// Тема оформления: фон, цвет кнопок, вид карточек и значок приложения.
/// Готовые темы лежат в `presets`, свои пользователь собирает в конструкторе.
struct AppTheme: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case color, picture }
    enum Pattern: String, Codable, CaseIterable { case none, dollar, coin, wave, dot, line }
    enum Picture: String, Codable, CaseIterable { case gold, cash, steel, ember, carbon, photo }
    enum Cards: String, Codable, CaseIterable { case solid, glass, line }
    enum Hero: String, Codable, CaseIterable {
        case krabs, krabsbig, krabscash, scrooge, goldruble, emberruble, vault

        /// Нарисован вместе с фоном, подложка ему не нужна
        var isComplete: Bool { [.goldruble, .emberruble, .vault].contains(self) }
    }

    var id: String
    var title: String
    var kind = Kind.color
    var top: UInt32 = 0x7B3FA0
    var bottom: UInt32 = 0xE63535
    var pattern = Pattern.none
    var picture = Picture.gold
    /// Имя файла своего фото и его средний цвет
    var photo: String?
    var photoColor: UInt32?
    /// 0.3…1
    var brightness = 1.0
    var blur = 0.0
    /// nil — подобрать под фон
    var accentColor: UInt32?
    var cards = Cards.solid
    var corner = 24.0
    var hero = Hero.krabs
    /// Подложка значка; nil — подобрать под фон
    var plate: Int?

    static let presets: [AppTheme] = [
        .init(id: "scrooge", title: "Скрудж", kind: .picture, picture: .gold, accentColor: 0xFFC94D, hero: .scrooge, plate: 6),
        .init(id: "krabs", title: "Крабс", accentColor: 0x86EB95, hero: .krabs),
        .init(id: "cash", title: "Крабс в деньгах", kind: .picture, picture: .cash, brightness: 0.7, blur: 3,
              accentColor: 0x86EB95, hero: .krabsbig, plate: 1),
        .init(id: "blackgold", title: "Чёрное золото", kind: .picture, picture: .steel, accentColor: 0xE9BE62,
              cards: .line, corner: 10, hero: .goldruble),
        .init(id: "ember", title: "Раскалённый", kind: .picture, picture: .ember, accentColor: 0xFF6A45,
              corner: 8, hero: .emberruble),
        .init(id: "vault", title: "Сейф", kind: .picture, picture: .carbon, accentColor: 0xD3D9E3,
              corner: 8, hero: .vault),
        .init(id: "ocean", title: "Океан", top: 0x16357F, bottom: 0x0A1230, pattern: .wave, accentColor: 0xFFB35C,
              cards: .glass, hero: .krabscash, plate: 3),
        .init(id: "emerald", title: "Изумруд", top: 0x0B6B45, bottom: 0x04231A, pattern: .dollar,
              accentColor: 0xFFE27A, hero: .scrooge),
        .init(id: "wine", title: "Вишня", top: 0xC2447F, bottom: 0x3A1242, pattern: .coin, accentColor: 0xFFE27A,
              hero: .krabsbig),
        .init(id: "graphite", title: "Графит", top: 0x39455C, bottom: 0x11141C, pattern: .dot, accentColor: 0x9ADCF7,
              cards: .line, corner: 14, hero: .scrooge)
    ]

    /// Переходы для фона в конструкторе
    static let gradients: [(top: UInt32, bottom: UInt32)] = [
        (0x7B3FA0, 0xE63535), (0x5A2C86, 0xFF8A3D), (0xC2447F, 0x3A1242), (0x16357F, 0x0A1230),
        (0x0B7285, 0x0A2540), (0x0B6B45, 0x04231A), (0x8A5A12, 0x241404), (0x4B2A8C, 0x160C33),
        (0x8C1F2F, 0x1F070D), (0x39455C, 0x11141C), (0x1A1C22, 0x0B0C0F), (0x000000, 0x000000)
    ]

    /// Подложки значка. Порядок совпадает с номерами в именах `AppIcon-<герой>-<номер>`
    static let plates: [(top: UInt32, bottom: UInt32)] = [
        (0x7B3FA0, 0xE63535), (0x5A2C86, 0xFF8A3D), (0xFF6FA0, 0x7A1F5C), (0x0FA3A3, 0x0A3560),
        (0x0B6B45, 0x041F16), (0x2F6BFF, 0x0A1550), (0xE9B23A, 0x7A3F06), (0x3A4256, 0x14171F)
    ]

    static let accents: [UInt32] = [0x86EB95, 0xFFC94D, 0x9ADCF7, 0xFFB35C, 0xFF9EC4, 0xBBAEFF, 0xB9F08A,
                                    0x5FE0DC, 0xFFE27A, 0xFFFFFF]

    /// Имя альтернативного значка; nil — основной
    var iconName: String? {
        if hero.isComplete { return "AppIcon-\(hero.rawValue)" }
        let n = ThemeLook(self).plate
        return hero == .scrooge && n == 6 ? nil : "AppIcon-\(hero.rawValue)-\(n)"
    }
}

/// Цвет без прозрачности, компоненты 0…255
struct RGB: Equatable {
    var r, g, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ hex: UInt32) { self.init(Double(hex >> 16 & 0xFF), Double(hex >> 8 & 0xFF), Double(hex & 0xFF)) }

    static let white = RGB(255, 255, 255)
    static let black = RGB(0, 0, 0)

    var hex: UInt32 {
        func c(_ v: Double) -> UInt32 { UInt32(max(0, min(255, v.rounded()))) }
        return c(r) << 16 | c(g) << 8 | c(b)
    }

    func mixed(_ o: RGB, _ t: Double) -> RGB {
        RGB(r * (1 - t) + o.r * t, g * (1 - t) + o.g * t, b * (1 - t) + o.b * t)
    }

    var luminance: Double {
        func f(_ v: Double) -> Double {
            let x = v / 255
            return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }

    func contrast(_ o: RGB) -> Double {
        let a = luminance, b = o.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Градусы; у серого оттенка нет
    var hue: Double? {
        let top = max(r, g, b), d = top - min(r, g, b)
        guard d >= 12 else { return nil }
        let h = top == r ? (g - b) / d : top == g ? (b - r) / d + 2 : (r - g) / d + 4
        return (h < 0 ? h + 6 : h) * 60
    }

    func distance(_ o: RGB) -> Double { pow(r - o.r, 2) + pow(g - o.g, 2) + pow(b - o.b, 2) }
}

/// Готовые цвета темы. Здесь же следим за читаемостью: слишком светлый фон темнеет,
/// карточки становятся плотнее, а цвет кнопок светлее, пока текст не читается уверенно.
struct ThemeLook {
    let top, bottom: RGB
    /// Общий тон фона: из него карточки, виджеты и значок
    let tint: RGB
    let card: RGB
    let cardOpacity: Double
    /// Карточка вместе с самым светлым местом фона под ней
    let cardWorst: RGB
    let accent: RGB
    let plate: Int
    let brightness: Double

    /// Самый бледный текст на карточках
    static let caption = RGB(0xD5D9E4)

    init(_ t: AppTheme) {
        func fit(_ hex: UInt32) -> RGB {
            var c = RGB(hex)
            while c.contrast(.white) < 4.6 { c = c.mixed(.black, 0.04) }
            return c
        }
        let picture = t.kind == .picture
        let a = fit(t.top), b = fit(t.bottom)
        top = a
        bottom = b

        let photo = RGB(t.photoColor ?? 0x2C2E3A)
        var bright = min(1, max(0.3, t.brightness))
        if picture, t.picture == .photo {
            // Светлое фото под белым заголовком приглушаем сильнее, чем просили
            while bright > 0.3, RGB.black.mixed(photo, bright).contrast(.white) < 4.6 { bright -= 0.02 }
        }
        brightness = bright

        let tone: RGB, worst: RGB
        if picture {
            let bright = RGB.black.mixed(RGB(230, 230, 230), bright)
            switch t.picture {
            case .gold: tone = RGB(70, 46, 12); worst = bright
            case .cash: tone = RGB(52, 50, 110); worst = bright
            case .steel, .carbon: tone = RGB(34, 35, 40); worst = RGB(70, 74, 82)
            case .ember: tone = RGB(34, 35, 40); worst = RGB(235, 60, 20)
            case .photo: tone = photo.mixed(.black, 0.5); worst = bright
            }
        } else {
            tone = a.mixed(b, 0.45)
            worst = a.luminance > b.luminance ? a : b
        }
        tint = tone

        let base = tone.mixed(RGB(8, 8, 14), t.cards == .solid ? 0.7 : 0.8)
        var alpha = t.cards == .solid ? 0.9 : t.cards == .glass ? 0.5 : 0.4
        while alpha < 0.97, worst.mixed(base, alpha).contrast(Self.caption) < 5 { alpha += 0.02 }
        card = base
        cardOpacity = alpha
        let under = worst.mixed(base, alpha)
        cardWorst = under

        var color: RGB
        if let own = t.accentColor {
            color = RGB(own)
        } else {
            // Самый непохожий на фон цвет: кнопки должны быть заметны
            let hues = (picture ? [tone.hue] : [a.hue, b.hue]).compactMap { $0 }
            func far(_ c: UInt32) -> Double {
                guard let h = RGB(c).hue else { return 0 }
                return hues.map { let d = abs($0 - h); return min(d, 360 - d) }.min() ?? 0
            }
            let list = AppTheme.accents.dropLast()
            color = RGB(hues.isEmpty ? 0xFFC94D : list.dropFirst().reduce(list[0]) { far($1) > far($0) ? $1 : $0 })
        }
        while under.contrast(color) < 4.5 { color = color.mixed(.white, 0.06) }
        accent = color

        if let own = t.plate, AppTheme.plates.indices.contains(own) {
            plate = own
        } else {
            let x = picture ? tone : RGB(t.top), y = picture ? tone : RGB(t.bottom)
            func far(_ i: Int) -> Double {
                RGB(AppTheme.plates[i].top).distance(x) + RGB(AppTheme.plates[i].bottom).distance(y)
            }
            plate = AppTheme.plates.indices.min { far($0) < far($1) } ?? 0
        }
    }
}
