import SwiftUI
import UIKit

/// Тема оформления: герой, его фон, цвет кнопок и значок приложения.
/// Выбранная хранится в UserDefaults ("theme"); незнакомое имя (темы прошлых версий) — это Скрудж.
enum AppTheme: String, CaseIterable, Identifiable {
    case scrooge, krabs
    var id: String { rawValue }

    static let storageKey = "theme"

    init(stored raw: String?) { self = AppTheme(rawValue: raw ?? "") ?? .scrooge }

    static var current: AppTheme { AppTheme(stored: UserDefaults.standard.string(forKey: storageKey)) }

    var title: String {
        switch self {
        case .scrooge: "Скрудж"
        case .krabs: "Крабс"
        }
    }

    /// Картинка на весь экран; уже приглушена, чтобы текст читался
    var picture: Image { Image("Background-" + rawValue) }

    /// Цвет под картинкой
    var background: Color {
        switch self {
        case .scrooge: Color(hex: 0x090603)
        case .krabs: Color(hex: 0x181A3A)
        }
    }

    /// Заливка карточек и строк форм: плотная, чтобы рисунок не мешал суммам
    var card: Color {
        switch self {
        case .scrooge: Color(hex: 0x1E1509).opacity(0.8)
        case .krabs: Color(hex: 0x1A183E).opacity(0.86)
        }
    }

    var accent: Color {
        switch self {
        case .scrooge: Color(hex: 0xFFC94D)
        case .krabs: Color(hex: 0x86EB95)
        }
    }

    /// Текст на кнопке цвета темы: оба цвета светлые, белый на них не читается
    var onAccent: Color { Color(hex: 0x0C0D10) }

    /// Имя альтернативного значка; nil — основной
    var iconName: String? { self == .scrooge ? nil : "AppIcon-Krabs" }

    /// Картинка значка для выбора темы
    var iconPreview: UIImage? { UIImage(named: "icon_preview_\(rawValue)") }
}

/// Цвет акцента текущей темы (кнопки, полосы, выделения)
var accentBlue: Color { AppTheme.current.accent }

enum AppIconManager {
    /// Ставит значок темы. iOS сама покажет системное уведомление о смене.
    @MainActor
    static func apply(_ theme: AppTheme) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != theme.iconName else { return }
        app.setAlternateIconName(theme.iconName) { _ in }
    }
}

// MARK: - Экран «Оформление»

/// Две темы. Нажал — сменились фон, цвет кнопок и значок
struct AppearanceView: View {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.scrooge.rawValue

    private var theme: AppTheme { AppTheme(stored: themeRaw) }

    var body: some View {
        ScrollView {
            HStack(spacing: 14) {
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
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground(theme: theme))
        .tint(theme.accent)
        .navigationTitle("Оформление")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Плитка темы: её фон и значок
private struct ThemeTile: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(spacing: 12) {
            theme.background
                .overlay(alignment: .bottom) { theme.picture.resizable().scaledToFill() }
                .overlay(alignment: .top) {
                    if let icon = theme.iconPreview {
                        Image(uiImage: icon).resizable().scaledToFill()
                            .frame(width: 104, height: 104)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .shadow(color: .black.opacity(0.45), radius: 11, y: 8)
                            .padding(.top, 32)
                    }
                }
                .frame(height: 330)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(selected ? theme.accent : .white.opacity(0.16), lineWidth: selected ? 3 : 1)
                }
                .contentShape(shape)
            Text(theme.title)
                .font(.headline)
                .foregroundStyle(selected ? theme.accent : .white)
        }
    }
}
