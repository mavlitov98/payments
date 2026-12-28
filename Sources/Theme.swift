import SwiftUI
import UIKit

/// Тема оформления. Выбранная хранится в UserDefaults ("theme").
enum AppTheme: String, CaseIterable, Identifiable {
    case midnight, graphite, emerald, sunset, amethyst, oled
    var id: String { rawValue }

    static let storageKey = "theme"
    static let iconFollowsKey = "iconFollowsTheme"
    static let iconKey = "appIcon"

    static var current: AppTheme {
        AppTheme(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .midnight
    }

    var title: String {
        switch self {
        case .midnight: "Полночь"
        case .graphite: "Графит"
        case .emerald: "Изумруд"
        case .sunset: "Закат"
        case .amethyst: "Аметист"
        case .oled: "OLED-чёрный"
        }
    }

    var background: Color {
        switch self {
        case .midnight: Color(hex: 0x0A0E1C)
        case .graphite: Color(hex: 0x0C0D10)
        case .emerald: Color(hex: 0x04130F)
        case .sunset: Color(hex: 0x160A14)
        case .amethyst: Color(hex: 0x0F0A1F)
        case .oled: .black
        }
    }

    /// Три размытых пятна фона: цвет и прозрачность
    var glows: [(color: Color, opacity: Double)] {
        switch self {
        case .midnight: [(Color(hex: 0x2D6BFF), 0.6), (Color(hex: 0x8B3DFF), 0.5), (Color(hex: 0x00B3A4), 0.45)]
        case .graphite: [(Color(hex: 0x3B4150), 0.7), (Color(hex: 0x2A2E38), 0.6), (Color(hex: 0x4B5162), 0.5)]
        case .emerald: [(Color(hex: 0x0E8F6E), 0.6), (Color(hex: 0x1F6F8B), 0.5), (Color(hex: 0x2BD67B), 0.35)]
        case .sunset: [(Color(hex: 0xFF6A3D), 0.45), (Color(hex: 0xC2185B), 0.5), (Color(hex: 0x7B2CBF), 0.5)]
        case .amethyst: [(Color(hex: 0x7C3AED), 0.6), (Color(hex: 0xDB2777), 0.4), (Color(hex: 0x4F46E5), 0.5)]
        case .oled: []
        }
    }

    var accent: Color {
        switch self {
        case .midnight: Color(hex: 0x5B95FF)
        case .graphite: Color(hex: 0x7A879C)
        case .emerald: Color(hex: 0x22C38E)
        case .sunset: Color(hex: 0xFF8A5B)
        case .amethyst: Color(hex: 0xA78BFA)
        case .oled: Color(hex: 0x0A84FF)
        }
    }

    var isFlat: Bool { self == .oled }

    /// Текст на кнопке цвета темы: на светлых акцентах белый не читается
    var onAccent: Color { self == .oled ? .white : Color(hex: 0x0C0D10) }

    /// Значок в цветах темы
    var icon: AppIcon { AppIcon(rawValue: rawValue) ?? .midnight }
}

/// Значок приложения: Скрудж в цветах темы или Крабс. Выбранный хранится в UserDefaults ("appIcon").
/// Значки тем называются так же, как сами темы
enum AppIcon: String, CaseIterable, Identifiable {
    case midnight, graphite, emerald, sunset, amethyst, oled
    case counting, rich, tears, safe
    var id: String { rawValue }

    var title: String {
        switch self {
        case .midnight: "Полночь"
        case .graphite: "Графит"
        case .emerald: "Изумруд"
        case .sunset: "Закат"
        case .amethyst: "Аметист"
        case .oled: "OLED"
        case .counting: "Касса"
        case .rich: "Богач"
        case .tears: "Слёзы"
        case .safe: "Заначка"
        }
    }

    /// Имя альтернативного значка; nil — основной
    var assetName: String? {
        switch self {
        case .midnight: nil
        case .oled: "AppIcon-OLED"
        default: "AppIcon-" + rawValue.capitalized
        }
    }

    /// Картинка значка для превью в настройках
    var preview: UIImage? { UIImage(named: "icon_preview_\(rawValue)") }
}

/// Цвет акцента текущей темы (кнопки, полосы, выделения)
var accentBlue: Color { AppTheme.current.accent }

enum AppIconManager {
    /// Ставит значок приложения. iOS сама покажет системное уведомление о смене.
    @MainActor
    static func apply(_ icon: AppIcon) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != icon.assetName else { return }
        app.setAlternateIconName(icon.assetName) { _ in }
    }
}

// MARK: - Экран «Оформление»

struct AppearanceView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppTheme.iconFollowsKey) private var iconFollows = true
    @AppStorage(AppTheme.iconKey) private var iconRaw = AppTheme.midnight.rawValue

    /// true — экран внутри «Настроек»
    var embedded = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .midnight }
    private var icon: AppIcon { iconFollows ? theme.icon : (AppIcon(rawValue: iconRaw) ?? .midnight) }

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content.toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { dismiss() } label: { Image(systemName: "checkmark") }
                            .buttonStyle(.glassProminent)
                            .accessibilityLabel("Готово")
                    }
                }
            }
        }
    }

    private var content: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    sectionLabel("ТЕМА")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                              spacing: 10) {
                        ForEach(AppTheme.allCases) { t in
                            Button {
                                withAnimation(.easeInOut(duration: 0.35)) { themeRaw = t.rawValue }
                                if iconFollows { AppIconManager.apply(t.icon) }
                            } label: {
                                ThemeTile(theme: t, selected: t == theme, accent: theme.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Тема \(t.title)")
                        }
                    }

                    sectionLabel("ЗНАЧОК ПРИЛОЖЕНИЯ").padding(.top, 12)
                    VStack(spacing: 0) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 5), spacing: 14) {
                            ForEach(AppIcon.allCases) { t in
                                Button {
                                    iconFollows = false
                                    iconRaw = t.rawValue
                                    AppIconManager.apply(t)
                                } label: {
                                    VStack(spacing: 6) {
                                        iconImage(t)
                                            .padding(3)
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                    .strokeBorder(t == icon ? theme.accent : .clear, lineWidth: 2)
                                            }
                                        Text(t.title)
                                            .font(.caption2.weight(t == icon ? .semibold : .regular))
                                            .foregroundStyle(t == icon ? Color.white : Color.secondary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Значок \(t.title)")
                            }
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 6)

                        Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)

                        Toggle("Менять вместе с темой", isOn: $iconFollows)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .onChange(of: iconFollows) { _, on in
                                if on { AppIconManager.apply(theme.icon) }
                            }
                    }
                    .card(22)

                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground(theme: theme))
            .tint(theme.accent)
            .navigationTitle("Оформление")
            .navigationBarTitleDisplayMode(.inline)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 6)
    }

    @ViewBuilder
    private func iconImage(_ t: AppIcon) -> some View {
        Group {
            if let img = t.preview {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Color.white.opacity(0.1)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.15), lineWidth: 0.5)
        }
    }
}

/// Плитка темы с мини-превью
struct ThemeTile: View {
    let theme: AppTheme
    let selected: Bool
    let accent: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        ZStack(alignment: .topLeading) {
            theme.background
            if theme.glows.count >= 2 {
                Circle().fill(theme.glows[0].color).frame(width: 90).blur(radius: 22)
                    .opacity(min(1, theme.glows[0].opacity + 0.15)).offset(x: -24, y: -30)
                Circle().fill(theme.glows[1].color).frame(width: 80).blur(radius: 22)
                    .opacity(min(1, theme.glows[1].opacity + 0.15)).offset(x: 110, y: 26)
            }
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(theme.isFlat ? Color(hex: 0x151518) : Color.white.opacity(0.12))
                    .frame(height: 22)
                Capsule().fill(theme.accent).frame(width: 64, height: 6)
                Spacer(minLength: 0)
                HStack {
                    Text(theme.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, accent)
                            .font(.system(size: 18))
                    }
                }
            }
            .padding(12)
        }
        .frame(height: 108)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(selected ? accent : Color.white.opacity(0.14), lineWidth: selected ? 2 : 1)
        }
        .shadow(color: .black.opacity(selected ? 0.35 : 0), radius: 10, y: 6)
        .contentShape(shape)
    }
}
