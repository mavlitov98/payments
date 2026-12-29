import SwiftUI
import UIKit

/// Тема оформления: спокойный фон с мягким светом, полупрозрачные карточки и цвет кнопок
enum AppTheme: String, CaseIterable, Identifiable {
    case black, titan, night, dusk, pine
    var id: String { rawValue }

    static let storageKey = "theme"

    static var current: AppTheme {
        AppTheme(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .black
    }

    var title: String {
        switch self {
        case .black: "Чёрный"
        case .titan: "Титан"
        case .night: "Полночь"
        case .dusk: "Сумерки"
        case .pine: "Сосна"
        }
    }

    /// Цвет сверху и снизу экрана, под пятнами света
    var base: (top: UInt32, bottom: UInt32) {
        switch self {
        case .black: (0x000000, 0x000000)
        case .titan: (0x141312, 0x141312)
        case .night: (0x0E1830, 0x070B17)
        case .dusk: (0x17122A, 0x17122A)
        case .pine: (0x0D211C, 0x07110F)
        }
    }

    /// Пятно света: центр и радиусы в долях экрана, цвет от центра к краю
    struct Glow {
        let x, y, rx, ry: CGFloat
        let stops: [(color: UInt32, opacity: Double, at: CGFloat)]
    }

    var glows: [Glow] {
        switch self {
        case .black: []
        case .titan:
            [Glow(x: 0.5, y: -0.08, rx: 1.2, ry: 0.6,
                  stops: [(0x5A534A, 1, 0), (0x35312D, 1, 0.38), (0x1B1917, 1, 0.72), (0x141312, 1, 1)])]
        case .night:
            [Glow(x: 0.82, y: -0.06, rx: 1.1, ry: 0.55,
                  stops: [(0x2A4C86, 1, 0), (0x1D3460, 0.55, 0.42), (0x0C1428, 0, 0.78)])]
        case .dusk:
            [Glow(x: 0.5, y: 1.08, rx: 1.1, ry: 0.5, stops: [(0x2F3B7A, 1, 0), (0x22285A, 0, 0.75)]),
             Glow(x: 1, y: 0.14, rx: 0.9, ry: 0.5, stops: [(0x7E4058, 1, 0), (0x5A2A44, 0, 0.72)]),
             Glow(x: 0.12, y: -0.04, rx: 0.9, ry: 0.46, stops: [(0x6B4180, 1, 0), (0x5C3874, 0, 0.78)])]
        case .pine:
            [Glow(x: 0.2, y: -0.08, rx: 1.2, ry: 0.58,
                  stops: [(0x2F6A58, 1, 0), (0x1C463A, 0.55, 0.42), (0x0A1A16, 0, 0.78)])]
        }
    }

    /// Заливка карточек и строк форм
    var card: Color {
        switch self {
        case .black: Color(hex: 0x1C1C1E)
        case .titan: Color(hex: 0xFFF8EE).opacity(0.085)
        case .night: Color(hex: 0x96B4FF).opacity(0.10)
        case .dusk: .white.opacity(0.10)
        case .pine: Color(hex: 0xBEFFE4).opacity(0.085)
        }
    }

    private var accentHex: UInt32 {
        switch self {
        case .black: 0x0A84FF
        case .titan: 0xE5CDA8
        case .night: 0x7DB2FF
        case .dusk: 0xFFB3A0
        case .pine: 0x8FE3BF
        }
    }

    var accent: Color { Color(hex: accentHex) }

    /// Текст на кнопке цвета темы: белый только на синем, остальные цвета светлые
    var onAccent: Color { self == .black ? .white : Color(hex: 0x0B0C0F) }

    /// Подложка под галочкой выбранного значка
    var background: Color { Color(hex: base.bottom) }

    /// Цвета для виджетов
    var widget: WLook {
        let c: (bg: UInt32, glow: UInt32, glow2: UInt32) = switch self {
        case .black: (0x1C1C1E, 0x1C1C1E, 0x1C1C1E)
        case .titan: (0x1F1C1A, 0x5A534A, 0x35312D)
        case .night: (0x0C1428, 0x1D3460, 0x2A4C86)
        case .dusk: (0x17122A, 0x6B4180, 0x7E4058)
        case .pine: (0x0A1A16, 0x2F6A58, 0x1C463A)
        }
        return WLook(bg: c.bg, glow: c.glow, glow2: c.glow2, accent: accentHex, lightText: self == .black)
    }

    /// После обновления: выбирает героя значка по старой теме и убирает то, что осталось от конструктора
    static func migrate() {
        let d = UserDefaults.standard
        if d.string(forKey: IconHero.storageKey) == nil {
            let old = d.string(forKey: storageKey) ?? ""
            d.set((["krabs", "cash"].contains(old) ? IconHero.krabs : .scrooge).rawValue, forKey: IconHero.storageKey)
        }
        for key in ["customThemes", "themeRevision"] { d.removeObject(forKey: key) }
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: "ThemePhotos"))
    }
}

/// Кто на значке приложения. Цвет за ним берётся из темы
enum IconHero: String, CaseIterable, Identifiable {
    case scrooge, krabs
    var id: String { rawValue }

    static let storageKey = "iconHero"

    static var current: IconHero {
        IconHero(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .scrooge
    }

    var title: String { self == .scrooge ? "Скрудж" : "Крабс" }

    /// Имя альтернативного значка; nil — основной
    func iconName(_ theme: AppTheme) -> String? {
        self == .scrooge && theme == .black ? nil : "AppIcon-\(rawValue)-\(theme.rawValue)"
    }

    func preview(_ theme: AppTheme) -> Image { Image("Icon-\(rawValue)-\(theme.rawValue)") }
}

/// Цвет акцента текущей темы (кнопки, полосы, выделения)
var accentBlue: Color { AppTheme.current.accent }

enum AppIconManager {
    /// Пока открыт выбор тем, значок не трогаем: iOS на каждую смену показывает своё окно
    static var paused = false

    /// Ставит значок по выбранным теме и герою. iOS сама покажет уведомление о смене.
    @MainActor
    static func apply() {
        let app = UIApplication.shared, name = IconHero.current.iconName(.current)
        guard !paused, app.supportsAlternateIcons, app.alternateIconName != name else { return }
        app.setAlternateIconName(name) { _ in }
    }
}

/// Фон темы: переход и пятна света, как на обоях iOS
struct ThemeBackdrop: View {
    let theme: AppTheme

    var body: some View {
        LinearGradient(colors: [Color(hex: theme.base.top), Color(hex: theme.base.bottom)],
                       startPoint: .top, endPoint: .bottom)
            .overlay {
                Canvas { ctx, size in
                    for g in theme.glows {
                        var c = ctx
                        c.translateBy(x: g.x * size.width, y: g.y * size.height)
                        c.scaleBy(x: g.rx * size.width, y: g.ry * size.height)
                        let gradient = Gradient(stops: g.stops.map {
                            .init(color: Color(hex: $0.color).opacity($0.opacity), location: $0.at)
                        })
                        c.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                               with: .radialGradient(gradient, center: .zero, startRadius: 0, endRadius: 1))
                    }
                }
            }
            .clipped()
    }
}

// MARK: - Экран «Оформление»

/// Пять тем и герой значка. Нажал — сразу применилось
struct AppearanceView: View {
    @AppStorage(AppTheme.storageKey) private var themeRaw = ""
    @AppStorage(IconHero.storageKey) private var heroRaw = ""

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .black }
    private var hero: IconHero { IconHero(rawValue: heroRaw) ?? .scrooge }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 18) {
                    ForEach(AppTheme.allCases) { t in
                        Button {
                            withAnimation(.easeInOut(duration: 0.35)) { themeRaw = t.rawValue }
                        } label: {
                            ThemeTile(theme: t, selected: t == theme)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Тема \(t.title)")
                        .accessibilityAddTraits(t == theme ? .isSelected : [])
                    }
                }
                HStack(spacing: 44) {
                    ForEach(IconHero.allCases) { h in
                        Button { withAnimation(.snappy) { heroRaw = h.rawValue } } label: { heroTile(h) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Значок \(h.title)")
                            .accessibilityAddTraits(h == hero ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .card(26)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground(theme: theme))
        .tint(theme.accent)
        .navigationTitle("Оформление")
        .navigationBarTitleDisplayMode(.inline)
        // Значок меняем один раз, когда с выбором определились
        .onAppear { AppIconManager.paused = true }
        .onDisappear {
            AppIconManager.paused = false
            AppIconManager.apply()
        }
    }

    private func heroTile(_ h: IconHero) -> some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return VStack(spacing: 10) {
            h.preview(theme)
                .resizable()
                .scaledToFit()
                .frame(width: 84, height: 84)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1))
                .selectionRing(h == hero, radius: 19, color: theme.accent)
            Text(h.title).font(.subheadline.weight(h == hero ? .bold : .medium))
        }
        .contentShape(Rectangle())
    }
}

private extension View {
    /// Кольцо выбранного: рядом с плиткой, а не поверх неё
    func selectionRing(_ on: Bool, radius: CGFloat, color: Color) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: radius + 5, style: .continuous)
                .strokeBorder(on ? color : .clear, lineWidth: 2.5)
                .padding(-5)
        }
    }
}

/// Маленький экран в цветах темы
private struct ThemeTile: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(spacing: 12) {
            ThemeBackdrop(theme: theme)
                .overlay(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(.white).frame(width: 52, height: 9).padding(.bottom, 5)
                        block {
                            VStack(alignment: .leading, spacing: 11) {
                                Capsule().fill(.white).frame(width: 40, height: 8)
                                Capsule().fill(.white.opacity(0.14))
                                    .overlay(alignment: .leading) { Capsule().fill(theme.accent).frame(width: 46) }
                                    .frame(height: 5)
                            }
                            .padding(.horizontal, 10)
                        }
                        block { Color.clear }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 20)
                }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 5) {
                        Capsule().fill(.white.opacity(0.16))
                        Circle().fill(.white.opacity(0.16)).frame(width: 22)
                    }
                    .frame(height: 22)
                    .padding(10)
                }
                .frame(height: 196)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1))
                .selectionRing(selected, radius: 24, color: theme.accent)
                .contentShape(shape)
            Text(theme.title).font(.subheadline.weight(selected ? .bold : .medium))
        }
        .foregroundStyle(.white)
    }

    private func block<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(theme.card)
            .overlay(content: content)
            .frame(height: 50)
    }
}
