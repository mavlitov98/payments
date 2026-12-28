import SwiftUI
import UIKit
import CoreImage

extension Color {
    init(_ c: RGB) { self.init(hex: c.hex) }

    /// 0xRRGGBB
    var hex: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGB(Double(r) * 255, Double(g) * 255, Double(b) * 255).hex
    }
}

// MARK: - Выбранная и свои темы

extension AppTheme {
    static let storageKey = "theme"
    static let customKey = "customThemes"
    /// Растёт при каждом изменении своей темы, чтобы экраны перекрасились и при том же имени
    static let revisionKey = "themeRevision"

    private static var cache: (id: String, theme: AppTheme, look: ThemeLook)?

    private static func load() -> (id: String, theme: AppTheme, look: ThemeLook) {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? ""
        if let c = cache, c.id == raw { return c }
        // Незнакомое имя (темы прошлых версий) — это Скрудж
        let theme = all.first { $0.id == raw } ?? presets[0]
        let new = (id: raw, theme: theme, look: ThemeLook(theme))
        cache = new
        return new
    }

    static var current: AppTheme { load().theme }
    static var currentLook: ThemeLook { load().look }
    static var all: [AppTheme] { custom + presets }

    static var custom: [AppTheme] {
        guard let data = UserDefaults.standard.data(forKey: customKey) else { return [] }
        return (try? JSONDecoder().decode([AppTheme].self, from: data)) ?? []
    }

    var isCustom: Bool { !Self.presets.contains { $0.id == id } }

    static func select(_ id: String) { UserDefaults.standard.set(id, forKey: storageKey) }

    /// Сохраняет свою тему и включает её
    static func save(_ theme: AppTheme) {
        var list = custom
        if let i = list.firstIndex(where: { $0.id == theme.id }) { list[i] = theme } else { list.insert(theme, at: 0) }
        select(theme.id)
        replaceCustom(list)
    }

    static func delete(_ theme: AppTheme) {
        if current.id == theme.id { select(presets[0].id) }
        replaceCustom(custom.filter { $0.id != theme.id })
    }

    static func replaceCustom(_ list: [AppTheme]) {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: customKey) }
        cache = nil
        d.set(d.integer(forKey: revisionKey) + 1, forKey: revisionKey)
        ThemePhotos.clean()
    }

    /// Копия под свободным именем: «Крабс 2», «Крабс 3»
    func copy() -> AppTheme {
        var t = self
        t.id = UUID().uuidString
        var words = title.split(separator: " ")
        if words.count > 1, let last = words.last, Int(last) != nil { words.removeLast() }
        let base = words.joined(separator: " ")
        let names = Set(Self.all.map(\.title))
        var n = 2
        while names.contains("\(base) \(n)") { n += 1 }
        t.title = "\(base) \(n)"
        return t
    }

    /// Цвет под картинкой и вокруг выбранного значка
    var background: Color { kind == .picture ? Color(hex: 0x08080C) : Color(look.bottom) }
    var accent: Color { Color(look.accent) }
    /// Текст на кнопке цвета темы: все цвета кнопок светлые, белый на них не читается
    var onAccent: Color { Color(hex: 0x0C0D10) }
    /// Заливка карточек и строк форм
    var card: Color { Color(look.card).opacity(look.cardOpacity) }

    var look: ThemeLook {
        let c = Self.load()
        return c.theme == self ? c.look : ThemeLook(self)
    }
}

/// Цвет акцента текущей темы (кнопки, полосы, выделения)
var accentBlue: Color { Color(AppTheme.currentLook.accent) }

enum AppIconManager {
    /// Пока открыт выбор тем, значок не трогаем: iOS на каждую смену показывает своё окно
    static var paused = false

    /// Ставит значок темы. iOS сама покажет системное уведомление о смене.
    @MainActor
    static func apply(_ theme: AppTheme) {
        let app = UIApplication.shared, name = theme.iconName
        guard !paused, app.supportsAlternateIcons, app.alternateIconName != name else { return }
        app.setAlternateIconName(name) { _ in }
    }
}

// MARK: - Картинки фона

/// Свои фото для фона: файлы в папке приложения
enum ThemePhotos {
    private static var folder: URL {
        let url = URL.applicationSupportDirectory.appending(path: "ThemePhotos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func data(_ name: String) -> Data? { try? Data(contentsOf: folder.appending(path: name)) }

    static func write(_ data: Data, name: String) {
        // Имя приходит и из резервной копии: берём только последнюю часть пути
        try? data.write(to: folder.appending(path: (name as NSString).lastPathComponent), options: .atomic)
    }

    /// Уменьшает и сохраняет фото; возвращает имя файла и средний цвет
    static func add(_ image: UIImage) -> (name: String, color: UInt32)? {
        guard let data = compressedPhoto(image), let small = UIImage(data: data) else { return nil }
        let name = UUID().uuidString + ".jpg"
        write(data, name: name)
        return (name, average(small))
    }

    /// Удаляет фото, которых нет ни в одной теме
    static func clean() {
        let used = Set(AppTheme.custom.compactMap(\.photo))
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !used.contains(name) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    private static func average(_ image: UIImage) -> UInt32 {
        var p = [UInt8](repeating: 0, count: 4)
        guard let cg = image.cgImage,
              let ctx = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0x808080 }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return RGB(Double(p[0]), Double(p[1]), Double(p[2])).hex
    }
}

/// Картинки фона: исходные, уменьшенные для плиток и заранее размытые, чтобы прокрутка не тормозила
enum ThemePicture {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 14
        return c
    }()

    private static func key(_ t: AppTheme) -> String {
        t.picture == .photo ? "photo-\(t.photo ?? "")" : t.picture.rawValue
    }

    private static func cached(_ key: String, _ make: () -> UIImage?) -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let image = make() else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    static func full(_ t: AppTheme) -> UIImage? {
        if t.picture != .photo { return UIImage(named: "Background-" + t.picture.rawValue) }
        return cached(key(t)) { t.photo.flatMap(ThemePhotos.data).flatMap(UIImage.init(data:)) }
    }

    static func thumb(_ t: AppTheme) -> UIImage? {
        cached("thumb-" + key(t)) {
            guard let img = full(t) else { return nil }
            let w: CGFloat = 480
            return img.preparingThumbnail(of: CGSize(width: w, height: w * img.size.height / max(img.size.width, 1)))
        }
    }

    /// Размытая копия для постоянного фона; `radius` — в точках экрана шириной около 400
    static func blurred(_ t: AppTheme) -> UIImage? {
        guard t.blur > 0 else { return full(t) }
        return cached("blur\(t.blur)-" + key(t)) {
            guard let cg = full(t)?.cgImage else { return nil }
            let source = CIImage(cgImage: cg)
            let sigma = t.blur * source.extent.width / 400
            let out = source.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: source.extent)
            return CIContext().createCGImage(out, from: source.extent).map { UIImage(cgImage: $0) }
        }
    }
}

// MARK: - Рисование

/// Узор поверх фона
struct ThemePattern: View {
    let pattern: AppTheme.Pattern
    var scale: CGFloat = 1

    var body: some View {
        Canvas { ctx, size in
            let line = StrokeStyle(lineWidth: 2.5 * scale, lineCap: .round)
            func fill(_ w: CGFloat, _ h: CGFloat, _ make: (inout Path) -> Void) {
                var tile = Path()
                make(&tile)
                for y in stride(from: 0, to: size.height, by: h * scale) {
                    for x in stride(from: 0, to: size.width, by: w * scale) {
                        let p = tile.applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale))
                        if pattern == .dot {
                            ctx.fill(p, with: .color(.white))
                        } else {
                            ctx.stroke(p, with: .color(.white), style: line)
                        }
                    }
                }
            }
            switch pattern {
            case .none: break
            case .dollar:
                fill(96, 96) { p in
                    for (x, y, angle) in [(24.0, 26.0, -14.0), (72, 74, 12)] {
                        p.addPath(Self.dollar, transform: CGAffineTransform(translationX: x, y: y)
                            .rotated(by: angle * .pi / 180))
                    }
                }
            case .coin:
                fill(96, 96) { p in
                    for c in [26.0, 74] {
                        for r in [15.0, 9] { p.addEllipse(in: CGRect(x: c - r, y: c - r, width: r * 2, height: r * 2)) }
                    }
                }
            case .wave:
                fill(60, 30) { p in
                    p.move(to: CGPoint(x: 0, y: 12))
                    p.addCurve(to: CGPoint(x: 30, y: 12), control1: CGPoint(x: 15, y: 0), control2: CGPoint(x: 15, y: 0))
                    p.addCurve(to: CGPoint(x: 60, y: 12), control1: CGPoint(x: 45, y: 24), control2: CGPoint(x: 45, y: 24))
                }
            case .dot:
                fill(24, 24) { $0.addEllipse(in: CGRect(x: 6, y: 6, width: 4, height: 4)) }
            case .line:
                fill(24, 24) { p in
                    p.move(to: CGPoint(x: 0, y: 24))
                    p.addLine(to: CGPoint(x: 24, y: 0))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let dollar = Path { p in
        p.move(to: CGPoint(x: 0, y: -15))
        p.addLine(to: CGPoint(x: 0, y: 15))
        p.move(to: CGPoint(x: 8, y: -6))
        p.addCurve(to: CGPoint(x: -8, y: -5), control1: CGPoint(x: 5, y: -12), control2: CGPoint(x: -8, y: -12))
        p.addCurve(to: CGPoint(x: 8, y: 6), control1: CGPoint(x: -8, y: 1), control2: CGPoint(x: 8, y: -1))
        p.addCurve(to: CGPoint(x: -9, y: 6), control1: CGPoint(x: 8, y: 12), control2: CGPoint(x: -6, y: 12))
    }
}

/// Фон темы. Для плиток берётся маленькая картинка, для конструктора размытие считается на лету
struct ThemeBackdrop: View {
    enum Mode { case screen, live, tile }

    let theme: AppTheme
    var mode = Mode.screen

    var body: some View {
        let look = theme.look
        if theme.kind == .picture {
            Color(hex: 0x08080C)
                .overlay {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: mode == .live ? theme.blur : mode == .tile ? theme.blur * 0.4 : 0, opaque: true)
                    }
                }
                .overlay(Color.black.opacity(1 - look.brightness))
                .overlay(alignment: .top) {
                    // Под шапкой своё фото темнее: там заголовок лежит прямо на нём
                    if theme.picture == .photo, mode != .tile {
                        LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 220)
                    }
                }
                .clipped()
        } else {
            LinearGradient(colors: [Color(look.top), Color(look.bottom)], startPoint: .top, endPoint: .bottom)
                .overlay {
                    if theme.pattern != .none {
                        ThemePattern(pattern: theme.pattern, scale: mode == .tile ? 0.7 : 1).opacity(0.13)
                    }
                }
                .clipped()
        }
    }

    private var image: UIImage? {
        switch mode {
        case .screen: ThemePicture.blurred(theme)
        case .live: ThemePicture.full(theme)
        case .tile: ThemePicture.thumb(theme)
        }
    }
}

/// Значок приложения, как он выглядит с этой темой
struct ThemeIcon: View {
    let hero: AppTheme.Hero
    let plate: Int
    let size: CGFloat

    init(theme: AppTheme, size: CGFloat) {
        hero = theme.hero
        plate = theme.look.plate
        self.size = size
    }

    var body: some View {
        PlateGradient(index: plate)
            .overlay { Image("Hero-" + hero.rawValue).resizable().scaledToFit() }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct PlateGradient: View {
    let index: Int

    var body: some View {
        let p = AppTheme.plates[index]
        LinearGradient(colors: [Color(hex: p.top), Color(hex: p.bottom)], startPoint: .top, endPoint: .bottom)
    }
}
