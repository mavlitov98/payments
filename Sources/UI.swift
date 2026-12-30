import SwiftUI

/// Действие для экранов. Сравнивается по имени: замыкания сравнить нельзя,
/// и без этого каждое обновление корня пересчитывало бы все разделы
struct AppAction: Equatable {
    let id: String
    let run: () -> Void

    init(id: String = "", run: @escaping () -> Void = {}) {
        self.id = id
        self.run = run
    }

    func callAsFunction() { run() }

    static func == (a: AppAction, b: AppAction) -> Bool { a.id == b.id }
}

extension EnvironmentValues {
    /// Открыть «Настройки» (показываются поверх всех вкладок)
    @Entry var showAppSettings = AppAction()
    /// То же, что «+» на текущей вкладке
    @Entry var addNew = AppAction()
}

/// Мелкий текст прямо на фоне темы: обычный серый на цветном фоне теряется
let onBackground = Color.white.opacity(0.78)

/// Подложка полей и переключателей: системный серый iOS. Видна и на фоне темы, и на карточке,
/// а цвет самой карточки на карточке сливается
let controlFill = Color(hex: 0x767680).opacity(0.24)

/// Шапка экрана: подзаголовок (для месяца — меню выбора) над большим заголовком,
/// справа — стрелки месяца (если есть) и шестерёнка настроек
struct ScreenHeader: View {
    let subtitle: String
    let title: String
    var month: Binding<Date>? = nil
    /// Нажатие на подзаголовок
    var onSubtitle: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                if let month {
                    MonthMenu(month: month)
                } else if let onSubtitle {
                    Button(action: onSubtitle) {
                        HStack(spacing: 4) {
                            Text(subtitle).lineLimit(1)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(onBackground)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(subtitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(onBackground)
                }
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if let month { MonthSwitcher(month: month) }
            SettingsGear()
        }
        .padding(.top, 8)
    }
}

/// «Январь 2027 ⌄» — меню: вернуться к текущему месяцу или выбрать другой
struct MonthMenu: View {
    @Binding var month: Date

    var body: some View {
        let current = Date.now.startOfMonth
        Menu {
            if !Calendar.current.isDate(month, equalTo: current, toGranularity: .month) {
                Button {
                    withAnimation(.snappy) { month = current }
                } label: {
                    Label("Вернуться к текущему", systemImage: "arrow.uturn.backward")
                }
                Divider()
            }
            ForEach(-6...6, id: \.self) { offset in
                let m = current.addingMonths(offset)
                Button {
                    withAnimation(.snappy) { month = m }
                } label: {
                    if Calendar.current.isDate(m, equalTo: month, toGranularity: .month) {
                        Label(m.monthTitle, systemImage: "checkmark")
                    } else {
                        Text(m.monthTitle)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(month.monthTitle).contentTransition(.numericText())
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(onBackground)
        }
        .tint(onBackground)
    }
}

/// Шестерёнка: открывает «Настройки»
struct SettingsGear: View {
    @Environment(\.showAppSettings) private var showSettings

    var body: some View {
        Button { showSettings() } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Настройки")
    }
}

struct MonthSwitcher: View {
    @Binding var month: Date

    var body: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { month = month.addingMonths(-1) }
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Предыдущий месяц")
            Button {
                withAnimation(.snappy) { month = month.addingMonths(1) }
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Следующий месяц")
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
    }
}

/// Карточка со строками. Заголовок внутри, вместе со своей суммой
/// Часть суммы в шапке блока: подпись, число и доля полосы того же цвета
struct SectionShare: Identifiable {
    let label: String
    let value: Double
    /// Доля полосы (0…1); 0 — только число
    var part: Double = 0
    let color: Color
    var valueColor: Color = .primary
    /// «+» перед числом
    var plus = false
    /// Кусочек стоит в конце полосы, а не вслед за остальными
    var atEnd = false
    /// Что открыть нажатием: одно — сразу, несколько — списком
    var actions: [(title: String, run: () -> Void)] = []
    var id: String { label }
}

struct GlassSection<Content: View>: View {
    let title: String
    var trailing: String = ""
    var trailingColor: Color = .secondary
    var trailingFont: Font = .footnote.weight(.semibold)
    /// Мелкая строка под заголовком
    var note: String = ""
    var noteColor: Color = .secondary
    /// Из чего сложилась сумма: полоса из частей и числа под ней
    var shares: [SectionShare] = []
    /// Галочка справа от заголовка: в блоке всё сделано
    var done = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // Размер везде один: длинное название сокращается в середине, дата в конце остаётся
                Text(title).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                if !trailing.isEmpty {
                    Text(trailing)
                        .font(trailingFont)
                        .monospacedDigit()
                        .foregroundStyle(trailingColor)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.trailing, done ? 30 : 0)
            .overlay(alignment: .trailing) {
                // Поверх строки: появление галочки не меняет её высоту
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.current.onAccent, accentBlue)
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityLabel("Всё оплачено")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            .padding(.bottom, !shares.isEmpty ? 10 : note.isEmpty ? 11 : 4)
            if !shares.isEmpty { sharesBlock }
            if !note.isEmpty {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(noteColor)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
            Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
            VStack(spacing: 0) { content }
                .padding(.vertical, 4)
        }
        .card(26)
    }

    private var sharesBlock: some View {
        VStack(spacing: 9) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    // Главное число первое, а полоса начинается с уже сделанного
                    ForEach(shares.filter { !$0.atEnd }.reversed()) { barPart($0, geo.size.width) }
                    Spacer(minLength: 0)
                    ForEach(shares.filter(\.atEnd)) { barPart($0, geo.size.width) }
                }
                .frame(width: geo.size.width, alignment: .leading)
                .background(.white.opacity(0.12))
                .clipShape(Capsule())
            }
            .frame(height: 4)
            HStack(alignment: .top, spacing: 6) {
                ForEach(shares) { s in
                    if s.actions.count > 1 {
                        Menu {
                            ForEach(s.actions.indices, id: \.self) { i in
                                Button(s.actions[i].title, action: s.actions[i].run)
                            }
                        } label: { shareCell(s) }
                        .buttonStyle(.plain)
                    } else if let only = s.actions.first {
                        Button(action: only.run) { shareCell(s) }
                            .buttonStyle(.plain)
                            .accessibilityHint(only.title)
                    } else {
                        shareCell(s)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    /// Маленькая доля остаётся заметной
    private func barPart(_ s: SectionShare, _ width: CGFloat) -> some View {
        Rectangle().fill(s.color)
            .frame(width: s.part > 0 ? max(width * CGFloat(min(s.part, 1)), 5) : 0)
    }

    private func shareCell(_ s: SectionShare) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle().fill(s.color).frame(width: 6, height: 6)
                Text(s.label).font(.caption).foregroundStyle(.secondary)
            }
            Text((s.plus ? "+" : "") + s.value.rubWhole)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(s.valueColor)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.1))
            .frame(height: 0.5)
            .padding(.leading, 70)
    }
}

/// Пустой экран: тонкий значок вкладки, что здесь будет и кнопка, с которой начать
struct EmptyScreen: View {
    let icon: Image
    let title: String
    let text: String
    var button: String? = nil
    /// Кнопка цвета темы; false — спокойная серая (например, «Вернуться в декабрь»)
    var prominent = true
    /// true — занимает весь экран под заголовком, содержимое по центру
    var fills = true
    /// Высота шапки над пустым экраном
    var reserved: CGFloat = 150
    var action: () -> Void = {}

    var body: some View {
        // Текст на карточке, как и всё остальное
        let block = content
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .card(28)
        if fills {
            block.containerRelativeFrame(.vertical) { height, _ in max(340, height - reserved - dockSpace + 30) }
        } else {
            block
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            icon
                .resizable()
                .scaledToFit()
                .frame(width: 76, height: 76)
                .fontWeight(.ultraLight)
                .foregroundStyle(.white.opacity(0.42))
                .accessibilityHidden(true)
                .padding(.bottom, 22)
            Text(title)
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 270)
                .padding(.top, 8)
            if let button {
                Button(action: action) {
                    Text(button)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(prominent ? AppTheme.current.onAccent : .white)
                        .padding(.horizontal, 24)
                        .frame(height: 50)
                        .background(Capsule().fill(prominent ? accentBlue : .white.opacity(0.11)))
                        .overlay(Capsule().strokeBorder(.white.opacity(prominent ? 0 : 0.12)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 26)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Выбор значков

/// Плитка с подписью; выбранная — с тонкой синей рамкой, подсветкой и галочкой
struct SelectableTile<Tile: View>: View {
    let selected: Bool
    let label: String
    /// Подпись в две строки — для длинных названий, плитки при этом шире
    var lines = 1
    @ViewBuilder let tile: Tile

    var body: some View {
        VStack(spacing: 6) {
            tile
                .padding(4)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(selected ? accentBlue.opacity(0.2) : Color.clear)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(selected ? accentBlue : Color.clear, lineWidth: 1.5)
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 17))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(AppTheme.current.onAccent, accentBlue)
                            .background(Circle().fill(AppTheme.current.background).padding(1))
                            .offset(x: 6, y: -6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .scaleEffect(selected ? 1 : 0.92)
            Text(label)
                .font(.caption2.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(lines, reservesSpace: true)
                .minimumScaleFactor(0.75)
                .frame(width: lines == 1 ? 66 : 76)
        }
        .animation(.snappy, value: selected)
    }
}

/// Сетка значков внутри Form
struct PickerGrid<Item: Identifiable, Tile: View>: View {
    let items: [Item]
    let isSelected: (Item) -> Bool
    let label: (Item) -> String
    @ViewBuilder let tile: (Item) -> Tile
    let onPick: (Item) -> Void
    var columns = 5
    var lines = 1

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 10) {
            ForEach(items) { item in
                Button { onPick(item) } label: {
                    SelectableTile(selected: isSelected(item), label: label(item), lines: lines) { tile(item) }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
    }
}

extension View {
    /// Карточка контента: заливка темы и тонкий блик по верхнему краю.
    /// Liquid Glass оставляем только для кнопок и панелей — стекло на стекле даёт артефакты.
    func card(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(AppTheme.current.card))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.05)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 0.6)
            }
            .clipShape(shape)
    }

    /// Фон строк Form, такой же, как у карточек
    func glassRows() -> some View {
        listRowBackground(AppTheme.current.card)
    }
}

// MARK: - Поля ввода сумм

/// Рамка поля для чисел: видно, что сюда вводят; при вводе подсвечивается цветом темы
struct NumberFieldBox: ViewModifier {
    let focused: Bool
    var radius: CGFloat = 12

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(.white.opacity(focused ? 0.11 : 0.07)))
            .overlay(shape.strokeBorder(focused ? accentBlue : .white.opacity(0.16), lineWidth: focused ? 1.5 : 1))
            .shadow(color: focused ? accentBlue.opacity(0.35) : .clear, radius: 8)
            .animation(.snappy(duration: 0.2), value: focused)
    }
}

extension View {
    /// Поле суммы как заголовок секции Form: без отступов, регистра и обрезки углов
    func amountHeader() -> some View {
        textCase(nil)
            .listRowInsets(EdgeInsets())
            .padding(.bottom, 10)
    }

    func numberFieldBox(focused: Bool, radius: CGFloat = 12) -> some View {
        modifier(NumberFieldBox(focused: focused, radius: radius))
    }
}

/// Сумма для поля ввода: только цифры и одна запятая, не больше двух знаков после неё,
/// без лишних нулей впереди, тысячи разделены неразрывным пробелом: 1 000, 10 000, 35 437,13
func groupedAmount(_ raw: String) -> String {
    var whole = "", frac = ""
    var comma = false
    for ch in raw {
        if ch.isASCII, ch.isNumber {
            if comma { if frac.count < 2 { frac.append(ch) } } else { whole.append(ch) }
        } else if (ch == "," || ch == "."), !comma {
            comma = true
        }
    }
    while whole.count > 1, whole.hasPrefix("0") { whole.removeFirst() }
    if whole.isEmpty, comma { whole = "0" }
    whole = String(whole.prefix(10))
    var grouped = ""
    for (i, ch) in whole.reversed().enumerated() {
        if i > 0, i % 3 == 0 { grouped.append("\u{00A0}") }
        grouped.append(ch)
    }
    grouped = String(grouped.reversed())
    return comma ? grouped + "," + frac : grouped
}

/// Главная сумма формы — отдельная карточка: подпись, крупное число и ₽.
/// Тысячи разделяются пробелом, цифры появляются и исчезают с анимацией.
/// При вводе карточка обводится цветом темы; нажатие в любом месте начинает ввод.
/// В Form ставится заголовком секции через `.amountHeader()`: заголовки не обрезаются
/// скруглением секции, поэтому рамка ровная по всем углам.
struct AmountField: View {
    var title: String = "Сумма"
    @Binding var text: String
    var color: Color = .white
    var unit: String = "₽"
    /// Сразу открыть клавиатуру, если сумма ещё не введена
    var autofocus = false
    /// Открыть клавиатуру, даже если число уже есть
    var always = false
    @FocusState private var focused: Bool
    @State private var didAutofocus = false

    private let numberFont = Font.system(size: 34, weight: .bold)
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(focused ? accentBlue : .secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // Видимое число с анимацией цифр; поверх — настоящее поле с прозрачным текстом,
                // от него остаются курсор и клавиатура
                Text(text.isEmpty ? "0" : text)
                    .font(numberFont)
                    .monospacedDigit()
                    .foregroundStyle(text.isEmpty ? Color.white.opacity(0.25) : color)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.25), value: text)
                    .accessibilityHidden(true)
                    .overlay(alignment: .leading) {
                        TextField("", text: $text)
                            .keyboardType(.decimalPad)
                            .font(numberFont)
                            .monospacedDigit()
                            .foregroundStyle(.clear)
                            .tint(accentBlue)
                            .focused($focused)
                            .padding(.trailing, -60)
                            .accessibilityLabel(title)
                    }
                Text(unit)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(shape)
        .onTapGesture { focused = true }
        .background(shape.fill(controlFill))
        .overlay(shape.strokeBorder(focused ? accentBlue : .clear, lineWidth: 1.5))
        .animation(.snappy(duration: 0.2), value: focused)
        .onAppear { text = groupedAmount(text) }
        .task {
            guard autofocus, !didAutofocus, always || text.isEmpty else { return }
            didAutofocus = true
            // Поле внутри Form принимает фокус только после того, как окно начало открываться
            try? await Task.sleep(for: .milliseconds(100))
            focused = true
        }
        .onChange(of: text) { _, new in
            let g = groupedAmount(new)
            if g != new { text = g }
        }
    }
}

/// Небольшое числовое поле в строке формы (ставка, остаток, доход): рамка, число и единица внутри
struct InlineNumberField: View {
    var placeholder: String = "0"
    @Binding var text: String
    let unit: String
    var minWidth: CGFloat = 96
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .focused($focused)
            Text(unit).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .frame(minWidth: minWidth, minHeight: 40)
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .numberFieldBox(focused: focused, radius: 10)
    }
}

/// То же поле, но для числового значения (доходы)
struct InlineValueField: View {
    @Binding var value: Double
    let unit: String
    var minWidth: CGFloat = 120
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField("0", value: $value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .focused($focused)
            Text(unit).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .frame(minWidth: minWidth, minHeight: 40)
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .numberFieldBox(focused: focused, radius: 10)
    }
}

/// Переключатель «один из нескольких» цвета темы (системный сегментный цвет темы не берёт).
/// Выбранный вариант — подложка цвета темы, она плавно переезжает между вариантами.
/// Место подложки считается внутри самого переключателя: если вместе с выбором меняется высота
/// соседних блоков, подложка едет вместе с рамкой и не выскакивает из неё.
struct ThemeSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    private let gap: CGFloat = 4

    var body: some View {
        HStack(spacing: gap) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let on = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(on ? .semibold : .medium))
                        .foregroundStyle(on ? AppTheme.current.onAccent : .white.opacity(0.75))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background {
            GeometryReader { geo in
                if let index = options.firstIndex(where: { $0.value == selection }) {
                    let count = CGFloat(options.count)
                    let width = max(0, (geo.size.width - gap * (count - 1)) / count)
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accentBlue)
                        .frame(width: width)
                        .offset(x: CGFloat(index) * (width + gap))
                }
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(controlFill))
        .geometryGroup()
    }
}

/// Фильтры раздела: ряд кнопок под заголовком, выбранная закрашена цветом темы
struct FilterChips<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let on = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(on ? AppTheme.current.onAccent : .white)
                        .padding(.horizontal, 17)
                        .frame(height: 40)
                        .background(Capsule().fill(on ? accentBlue : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Capsule())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Те же фильтры, когда их много: ряд листается, выбранный всегда виден целиком
struct ScrollingChips<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    let tab: AppTab

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                FilterChips(selection: $selection, options: options)
                    .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .ownsSideSwipe(in: tab)
            .onChange(of: selection) { _, new in
                guard let i = options.firstIndex(where: { $0.value == new }) else { return }
                withAnimation(.snappy) { reader.scrollTo(i, anchor: .center) }
            }
        }
        .padding(.horizontal, -20)
    }
}

/// Небольшое поле числа в стиле AmountField: подпись сверху, число крупно, анимация цифр
struct SmallAmountField: View {
    let title: String
    var placeholder: String = "0"
    @Binding var text: String
    let unit: String
    @FocusState private var focused: Bool

    private let numberFont = Font.system(size: 24, weight: .bold)
    private let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(focused ? accentBlue : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(text.isEmpty ? placeholder : text)
                    .font(numberFont)
                    .monospacedDigit()
                    .foregroundStyle(text.isEmpty ? Color.white.opacity(0.25) : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.25), value: text)
                    .accessibilityHidden(true)
                    .overlay(alignment: .leading) {
                        TextField("", text: $text)
                            .keyboardType(.decimalPad)
                            .font(numberFont)
                            .monospacedDigit()
                            .foregroundStyle(.clear)
                            .tint(accentBlue)
                            .focused($focused)
                            .padding(.trailing, -40)
                            .accessibilityLabel(title)
                    }
                Text(unit)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(shape)
        .onTapGesture { focused = true }
        .background(shape.fill(.white.opacity(focused ? 0.1 : 0.07)))
        .overlay(shape.strokeBorder(focused ? accentBlue : .clear, lineWidth: 1.5))
        .animation(.snappy(duration: 0.2), value: focused)
        .onAppear { text = groupedAmount(text) }
        .onChange(of: text) { _, new in
            let g = groupedAmount(new)
            if g != new { text = g }
        }
    }
}
