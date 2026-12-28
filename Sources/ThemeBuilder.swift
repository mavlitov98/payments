import SwiftUI
import PhotosUI

// MARK: - Экран «Оформление»

/// Все темы плитками. Нажал — тема включилась; карандаш открывает её в конструкторе
struct AppearanceView: View {
    @AppStorage(AppTheme.storageKey) private var themeID = ""
    @AppStorage(AppTheme.revisionKey) private var themeRevision = 0
    @State private var draft: AppTheme?

    var body: some View {
        // Читаем оба ключа, чтобы экран обновился и после правки своей темы
        let _ = (themeID, themeRevision)
        let current = AppTheme.current
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 2), spacing: 18) {
                Button { create() } label: { NewThemeTile() }
                    .buttonStyle(.plain)
                ForEach(AppTheme.all) { t in
                    Button {
                        withAnimation(.easeInOut(duration: 0.35)) { AppTheme.select(t.id) }
                    } label: {
                        ThemeTile(theme: t, selected: t.id == current.id)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Тема \(t.title)")
                    .accessibilityAddTraits(t.id == current.id ? .isSelected : [])
                    .contextMenu {
                        Button { edit(t) } label: { Label("Изменить", systemImage: "pencil") }
                        if t.isCustom {
                            Button { draft = t.copy() } label: { Label("Дублировать", systemImage: "plus.square.on.square") }
                            Button(role: .destructive) {
                                withAnimation(.snappy) { AppTheme.delete(t) }
                            } label: { Label("Удалить", systemImage: "trash") }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground(theme: current))
        .navigationTitle("Оформление")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { edit(current) } label: { Image(systemName: "pencil") }
                    .accessibilityLabel("Изменить тему")
            }
        }
        .fullScreenCover(item: $draft) { ThemeBuilder(theme: $0) }
        // Значок меняем один раз, когда с темой определились
        .onAppear { AppIconManager.paused = true }
        .onDisappear {
            AppIconManager.paused = false
            AppIconManager.apply(.current)
        }
    }

    /// Готовые темы не меняются: правим копию
    private func edit(_ theme: AppTheme) { draft = theme.isCustom ? theme : theme.copy() }

    private func create() {
        let names = Set(AppTheme.all.map(\.title))
        var title = "Моя тема", n = 2
        while names.contains(title) {
            title = "Моя тема \(n)"
            n += 1
        }
        draft = AppTheme(id: UUID().uuidString, title: title, top: 0x4B2A8C, bottom: 0x160C33, hero: .krabs)
    }
}

private let tileShape = RoundedRectangle(cornerRadius: 26, style: .continuous)

private struct NewThemeTile: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 34, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(height: 216)
                .background(tileShape.fill(.black.opacity(0.4)))
                .overlay(tileShape.strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
                .contentShape(tileShape)
            Text("Новая тема").font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.white)
    }
}

/// Плитка темы: её фон, значок и маленькая карточка
private struct ThemeTile: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        VStack(spacing: 10) {
            ThemeBackdrop(theme: theme, mode: .tile)
                .overlay(alignment: .top) {
                    ThemeIcon(theme: theme, size: 84)
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 8)
                        .padding(.top, 20)
                }
                .overlay(alignment: .bottom) { card.padding(12) }
                .frame(height: 216)
                .clipShape(tileShape)
                .overlay {
                    tileShape.strokeBorder(selected ? theme.accent : .white.opacity(0.22), lineWidth: selected ? 3 : 1)
                }
                .contentShape(tileShape)
            Text(theme.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    private var card: some View {
        VStack(spacing: 10) {
            Capsule().fill(.white.opacity(0.2)).frame(height: 4)
                .overlay {
                    GeometryReader { g in Capsule().fill(theme.accent).frame(width: g.size.width * 0.7) }
                }
            line(66, 0.85, on: true)
            line(48, 0.5, on: false)
        }
        .padding(12)
        .card(16, theme: theme)
    }

    private func line(_ width: CGFloat, _ opacity: Double, on: Bool) -> some View {
        HStack {
            Capsule().fill(.white.opacity(opacity)).frame(width: width, height: 7)
            Spacer(minLength: 4)
            Circle().fill(on ? theme.accent : .clear)
                .overlay(Circle().strokeBorder(.white.opacity(on ? 0 : 0.6), lineWidth: 1.5))
                .frame(width: 14, height: 14)
        }
    }
}

// MARK: - Конструктор

/// Сверху живой экран «Платежи», снизу настройки: всё меняется сразу
struct ThemeBuilder: View {
    private enum Page: String, CaseIterable {
        case background = "Фон", details = "Детали", icon = "Значок"
    }

    @Environment(\.dismiss) private var dismiss
    @State private var theme: AppTheme
    @State private var page = Page.background
    @State private var photoItem: PhotosPickerItem?

    init(theme: AppTheme) { _theme = State(initialValue: theme) }

    var body: some View {
        let look = theme.look
        ZStack {
            ThemeBackdrop(theme: theme, mode: .live)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                header
                // Панель снизу всегда целиком; на маленьком экране пример обрезается под ней
                Color.clear
                    .overlay(alignment: page == .icon ? .center : .top) {
                        if page == .icon {
                            iconPreview.transition(.opacity)
                        } else {
                            ThemePreview(theme: theme).transition(.opacity)
                        }
                    }
                    .clipped()
                panel(look)
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .foregroundStyle(.white)
        .tint(theme.accent)
        .preferredColorScheme(.dark)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                      let photo = ThemePhotos.add(image) else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    theme.kind = .picture
                    theme.picture = .photo
                    theme.photo = photo.name
                    theme.photoColor = photo.color
                    theme.brightness = 0.7
                    theme.blur = 0
                }
                photoItem = nil
            }
        }
    }

    private func set(_ change: () -> Void) { withAnimation(.easeInOut(duration: 0.25), change) }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                ThemePhotos.clean()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .glassEffect(.regular.interactive(), in: Circle())
            .accessibilityLabel("Закрыть")
            TextField("Название", text: $theme.title)
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .glassEffect(.regular, in: Capsule())
            Button {
                let title = theme.title.trimmingCharacters(in: .whitespaces)
                theme.title = title.isEmpty ? "Моя тема" : title
                withAnimation(.easeInOut(duration: 0.35)) { AppTheme.save(theme) }
                dismiss()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(theme.onAccent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(theme.accent))
                    .contentShape(Circle())
            }
            .accessibilityLabel("Сохранить")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private var iconPreview: some View {
        VStack(spacing: 12) {
            ThemeIcon(theme: theme, size: 168)
                .shadow(color: .black.opacity(0.45), radius: 22, y: 16)
            Text("Платежи").font(.body.weight(.semibold))
        }
    }

    // MARK: Панель

    private func panel(_ look: ThemeLook) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(Page.allCases, id: \.self) { p in
                        Button { withAnimation(.snappy(duration: 0.25)) { page = p } } label: {
                            Text(p.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(page == p ? 1 : 0.7))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(Capsule().fill(.white.opacity(page == p ? 0.18 : 0)))
                                .contentShape(Capsule())
                        }
                        .accessibilityAddTraits(page == p ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(Capsule().fill(.white.opacity(0.08)))
                Button { set(shuffle) } label: {
                    Image(systemName: "dice.fill")
                        .font(.system(size: 19))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.white.opacity(0.12)))
                        .contentShape(Circle())
                }
                .accessibilityLabel("Случайная тема")
            }
            .padding(.horizontal, 20)
            // Вкладки лежат друг на друге: высота панели одна, пример над ней не прыгает
            ZStack(alignment: .top) {
                backgroundPage.pageShown(page == .background)
                detailsPage(look).pageShown(page == .details)
                iconPage(look).pageShown(page == .icon)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                .fill(Color(hex: 0x16171C))
                .ignoresSafeArea()
        }
    }

    private func strip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14, content: content)
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
    }

    // Фон

    private var backgroundPage: some View {
        VStack(spacing: 8) {
            strip {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    VStack(spacing: 6) {
                        Image(systemName: "photo").font(.system(size: 21))
                        Text("Фото").font(.caption.weight(.semibold))
                    }
                    .frame(width: 60, height: 96)
                    .background(swatch.fill(.white.opacity(0.1)))
                    .picked(isPicture(.photo), swatch)
                }
                .accessibilityLabel("Своё фото")
                ForEach(AppTheme.Picture.allCases.filter { $0 != .photo }, id: \.self) { p in
                    Button {
                        set {
                            theme.kind = .picture
                            theme.picture = p
                            theme.brightness = p == .cash ? 0.7 : 1
                            theme.blur = p == .cash ? 3 : 0
                        }
                    } label: {
                        ThemeBackdrop(theme: AppTheme(id: "", title: "", kind: .picture, picture: p), mode: .tile)
                            .frame(width: 60, height: 96)
                            .clipShape(swatch)
                            .picked(isPicture(p), swatch)
                    }
                    .accessibilityLabel(p.title)
                }
                ForEach(AppTheme.gradients.indices, id: \.self) { i in
                    let g = AppTheme.gradients[i]
                    Button {
                        set {
                            theme.kind = .color
                            theme.top = g.top
                            theme.bottom = g.bottom
                        }
                    } label: {
                        swatch.fill(LinearGradient(colors: [Color(hex: g.top), Color(hex: g.bottom)],
                                                   startPoint: .top, endPoint: .bottom))
                            .frame(width: 60, height: 96)
                            .picked(theme.kind == .color && theme.top == g.top && theme.bottom == g.bottom, swatch)
                    }
                    .accessibilityLabel("Цвет \(i + 1)")
                }
            }
            ZStack {
                VStack(spacing: 14) {
                    HStack {
                        ColorPicker("Верх", selection: color(\.top), supportsOpacity: false).fixedSize()
                        Spacer()
                        ColorPicker("Низ", selection: color(\.bottom), supportsOpacity: false).fixedSize()
                    }
                    .frame(height: 44)
                    HStack {
                        ForEach(AppTheme.Pattern.allCases, id: \.self) { p in
                            if p != .none { Spacer(minLength: 0) }
                            Button { set { theme.pattern = p } } label: { patternTile(p) }
                                .accessibilityLabel(p.title)
                        }
                    }
                }
                .pageShown(theme.kind == .color)
                VStack(spacing: 14) {
                    slider("Яркость", $theme.brightness, 0.3...1)
                    slider("Размытие", $theme.blur, 0...20)
                }
                .pageShown(theme.kind == .picture)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 20)
        }
    }

    private let swatch = RoundedRectangle(cornerRadius: 16, style: .continuous)

    private func isPicture(_ p: AppTheme.Picture) -> Bool { theme.kind == .picture && theme.picture == p }

    private func patternTile(_ p: AppTheme.Pattern) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return shape.fill(.white.opacity(0.1))
            .overlay {
                if p == .none {
                    Image(systemName: "circle.slash").foregroundStyle(.white.opacity(0.7))
                } else {
                    ThemePattern(pattern: p, scale: p == .dot || p == .line ? 0.7 : 0.46).opacity(0.85)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(shape)
            .picked(theme.pattern == p, shape)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 14) {
            Text(title).frame(width: 92, alignment: .leading)
            Slider(value: value, in: range).accessibilityLabel(title)
        }
        .frame(height: 44)
    }

    private func color(_ path: WritableKeyPath<AppTheme, UInt32>) -> Binding<Color> {
        Binding(get: { Color(hex: theme[keyPath: path]) }, set: { theme[keyPath: path] = $0.hex })
    }

    // Детали

    private func detailsPage(_ look: ThemeLook) -> some View {
        VStack(spacing: 14) {
            strip {
                Button { set { theme.accentColor = nil } } label: {
                    dot(Color(autoLook.accent), picked: theme.accentColor == nil) {
                        Text("Авто").foregroundStyle(theme.onAccent)
                    }
                }
                .accessibilityLabel("Цвет кнопок подобрать под фон")
                ForEach(AppTheme.accents, id: \.self) { c in
                    Button { set { theme.accentColor = c } } label: { dot(Color(hex: c), picked: theme.accentColor == c) {} }
                        .accessibilityLabel("Цвет кнопок")
                }
                ColorPicker("Свой цвет кнопок", selection: Binding(get: { theme.accent }, set: { theme.accentColor = $0.hex }),
                            supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 44, height: 44)
            }
            HStack(spacing: 14) {
                ForEach(AppTheme.Cards.allCases, id: \.self) { kind in
                    Button { set { theme.cards = kind } } label: { cardTile(kind) }
                        .accessibilityAddTraits(theme.cards == kind ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            slider("Углы", $theme.corner, 4...32)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 20)
        }
    }

    private var autoLook: ThemeLook {
        var t = theme
        t.accentColor = nil
        t.plate = nil
        return ThemeLook(t)
    }

    private func dot<Label: View>(_ fill: Color, picked: Bool, @ViewBuilder label: () -> Label) -> some View {
        Circle().fill(fill)
            .overlay { label().font(.caption.weight(.bold)) }
            .frame(width: 44, height: 44)
            .picked(picked, Circle())
    }

    private func cardTile(_ kind: AppTheme.Cards) -> some View {
        var t = theme
        t.cards = kind
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 9) {
            ThemeBackdrop(theme: t, mode: .tile)
                .overlay {
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(.white).frame(width: 46, height: 6)
                        Capsule().fill(t.accent).frame(width: 28, height: 6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .card(12, theme: t)
                    .padding(11)
                }
                .frame(height: 70)
                .clipShape(shape)
                .picked(theme.cards == kind, shape)
            Text(kind.title).font(.footnote.weight(.semibold))
        }
    }

    // Значок

    private func iconPage(_ look: ThemeLook) -> some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                ForEach(AppTheme.Hero.allCases, id: \.self) { h in
                    Button { set { theme.hero = h } } label: {
                        ThemeIcon(theme: icon(h), size: 64)
                            .picked(theme.hero == h, RoundedRectangle(cornerRadius: 14.4, style: .continuous))
                    }
                    .accessibilityLabel(h.title)
                }
            }
            strip {
                Button { set { theme.plate = nil } } label: {
                    PlateGradient(index: autoLook.plate)
                        .overlay { Text("Авто").font(.caption.weight(.bold)) }
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                        .picked(theme.plate == nil, Circle())
                }
                .accessibilityLabel("Подложку подобрать под фон")
                ForEach(AppTheme.plates.indices, id: \.self) { i in
                    Button { set { theme.plate = i } } label: {
                        PlateGradient(index: i)
                            .frame(width: 44, height: 44)
                            .clipShape(Circle())
                            .picked(theme.plate == i, Circle())
                    }
                    .accessibilityLabel("Подложка \(i + 1)")
                }
            }
            // У металлических значков фон свой
            .opacity(theme.hero.isComplete ? 0.3 : 1)
            .disabled(theme.hero.isComplete)
        }
        .padding(.top, 6)
    }

    private func icon(_ hero: AppTheme.Hero) -> AppTheme {
        var t = theme
        t.hero = hero
        return t
    }

    private func shuffle() {
        let g = AppTheme.gradients.dropLast(2).randomElement() ?? AppTheme.gradients[0]
        theme.kind = .color
        theme.top = g.top
        theme.bottom = g.bottom
        theme.pattern = AppTheme.Pattern.allCases.randomElement() ?? .none
        theme.accentColor = nil
        theme.cards = AppTheme.Cards.allCases.randomElement() ?? .solid
        theme.corner = Double(Int.random(in: 8...30))
        theme.hero = AppTheme.Hero.allCases.randomElement() ?? .krabs
        theme.plate = nil
    }
}

private extension View {
    /// Кольцо вокруг выбранного; у остальных тонкая рамка
    func picked<S: InsettableShape>(_ on: Bool, _ shape: S) -> some View {
        overlay(shape.strokeBorder(.white.opacity(on ? 0 : 0.16), lineWidth: 1))
            .overlay(shape.inset(by: -5).strokeBorder(.white.opacity(on ? 1 : 0), lineWidth: 2.5))
            .contentShape(shape)
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Одна из страниц, лежащих на одном месте
    func pageShown(_ on: Bool) -> some View {
        opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
    }
}

private extension AppTheme.Picture {
    var title: String {
        switch self {
        case .gold: "Золото"
        case .cash: "Доллары"
        case .steel: "Чёрный металл"
        case .ember: "Жар"
        case .carbon: "Карбон"
        case .photo: "Своё фото"
        }
    }
}

private extension AppTheme.Pattern {
    var title: String {
        switch self {
        case .none: "Без узора"
        case .dollar: "Доллары"
        case .coin: "Монеты"
        case .wave: "Волны"
        case .dot: "Точки"
        case .line: "Полосы"
        }
    }
}

private extension AppTheme.Cards {
    var title: String {
        switch self {
        case .solid: "Плотные"
        case .glass: "Стекло"
        case .line: "Контур"
        }
    }
}

private extension AppTheme.Hero {
    var title: String {
        switch self {
        case .krabs: "Крабс"
        case .krabsbig: "Крабс крупно"
        case .krabscash: "Крабс с деньгами"
        case .scrooge: "Скрудж"
        case .goldruble: "Золотой рубль"
        case .emberruble: "Раскалённый рубль"
        case .vault: "Замок сейфа"
        }
    }
}

// MARK: - Пример экрана

/// Кусочек «Платежей» в цветах собираемой темы
private struct ThemePreview: View {
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Платежи").font(.system(size: 30, weight: .bold))
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Аванс 10 января").font(.title3.weight(.semibold))
                    Spacer(minLength: 8)
                    Text("свободно 5 600 ₽").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Capsule().fill(.white.opacity(0.14))
                    .overlay {
                        GeometryReader { g in Capsule().fill(theme.accent).frame(width: g.size.width * 0.82) }
                    }
                    .frame(height: 4)
                    .padding(.top, 10)
                    .padding(.bottom, 13)
                row("cat:home", "Ипотека", "12 января", "32 000 ₽", paid: true)
                row("cat:credit", "Кредит", "18 января", "10 500 ₽", paid: false)
                row("cat:internet", "Интернет", "22 января", "900 ₽", paid: false)
            }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            .card(26, theme: theme)
        }
        .padding(.horizontal, 20)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityHidden(true)
    }

    private func row(_ icon: String, _ title: String, _ date: String, _ sum: String, paid: Bool) -> some View {
        HStack(spacing: 12) {
            PaymentIcon(icon: icon, image: nil, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(date).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(sum).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(paid ? Color.primary : moneyOut)
            Image(systemName: paid ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 25))
                .foregroundStyle(paid ? theme.accent : .white.opacity(0.4))
        }
        .frame(height: 60)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5) }
    }
}
