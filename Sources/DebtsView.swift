import SwiftUI
import SwiftData
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

/// Деньги, которые уходят: обычный белый, чтобы суммы не спорили с цветом темы
let moneyOut = Color.white
/// На что обратить внимание: близкий срок, не хватает, не указано
let attention = Color(hex: 0xFFB340)
let gaveColor = moneyOut               // дал — деньги ушли
let tookColor = Color(hex: 0x7EE2A0)   // взял — деньги пришли

// MARK: - Вкладка «Долги»

struct DebtsView: View {
    @Environment(\.tabTap) private var tabTap
    @State private var path = NavigationPath()
    @Environment(\.addNew) private var addNew
    @Environment(\.modelContext) private var ctx
    @Query(sort: \DebtPerson.name) private var people: [DebtPerson]
    @Query(sort: \DebtEntry.date, order: .reverse) private var entries: [DebtEntry]
    @State private var search = ""
    @State private var showSettled = false

    var body: some View {
        let book = DebtBook(people: people, entries: entries)
        let visible = people.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        let owedToMe = visible.filter { book.balance(of: $0) > 0 }.sorted { book.balance(of: $0) > book.balance(of: $1) }
        let iOwe = visible.filter { book.balance(of: $0) < 0 }.sorted { book.balance(of: $0) < book.balance(of: $1) }
        let settled = visible.filter { book.balance(of: $0) == 0 }
        let toMeSum = owedToMe.reduce(0) { $0 + book.balance(of: $1) }
        let iOweSum = iOwe.reduce(0) { $0 - book.balance(of: $1) }

        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(subtitle: people.isEmpty ? "Пока никого" : "\(people.count) в списке",
                                 title: "Долги")

                    if people.isEmpty {
                        EmptyScreen(icon: Image("EmptyDebts"),
                                    title: "Все в расчёте",
                                    text: "Запиши, кому дал или у кого взял, чтобы не держать в голове",
                                    button: "Записать долг") { addNew() }
                    }

                    if people.count > 6 {
                        DebtSearchField(text: $search)
                    }

                    if !owedToMe.isEmpty {
                        GlassSection(title: "Мне должны", trailing: toMeSum.rubWhole, trailingColor: tookColor,
                                     trailingFont: .title3.weight(.bold)) { personRows(owedToMe, book) }
                    }
                    if !iOwe.isEmpty {
                        GlassSection(title: "Я должен", trailing: iOweSum.rubWhole, trailingColor: gaveColor,
                                     trailingFont: .title3.weight(.bold)) { personRows(iOwe, book) }
                    }
                    if !settled.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                withAnimation(.snappy) { showSettled.toggle() }
                            } label: {
                                HStack {
                                    Text("В расчёте: \(settled.count)").foregroundStyle(.secondary)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .rotationEffect(.degrees(showSettled ? 180 : 0))
                                }
                                .padding(.horizontal, 16)
                                .frame(minHeight: 50)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if showSettled {
                                VStack(spacing: 0) { personRows(settled, book) }
                                    .padding(.bottom, 4)
                            }
                        }
                        .card(26)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, dockSpace)
            }
            .rootScroll()
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DebtPerson.self) { DebtPersonView(person: $0) }
        }
        .preference(key: NestedPageKey.self, value: !path.isEmpty)
        .onChange(of: tabTap) { path = NavigationPath() }
    }

    @ViewBuilder
    private func personRows(_ list: [DebtPerson], _ book: DebtBook) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.id) { index, p in
            if index > 0 { RowDivider() }
            NavigationLink(value: p) {
                DebtPersonRow(person: p, balance: book.balance(of: p), due: book.due(of: p),
                              last: book.lastDate(of: p))
            }
            .buttonStyle(.plain)
        }
    }

}

/// Поиск по именам, одинаковый в разделе и в выборе человека
private struct DebtSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Поиск", text: $text)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .card(16)
    }
}

/// Значки для людей и объектов
struct DebtIcon: Identifiable {
    let id: String
    let symbol: String
    let name: String

    static let letter = "letter"
    static let all: [DebtIcon] = [
        .init(id: letter, symbol: "textformat", name: "Буква"),
        .init(id: "person", symbol: "person.fill", name: "Человек"),
        .init(id: "family", symbol: "figure.2.and.child.holdinghands", name: "Семья"),
        .init(id: "heart", symbol: "heart.fill", name: "Близкий"),
        .init(id: "work", symbol: "briefcase.fill", name: "Работа"),
        .init(id: "bank", symbol: "building.columns.fill", name: "Банк"),
        .init(id: "house", symbol: "house.fill", name: "Дом"),
        .init(id: "hammer", symbol: "hammer.fill", name: "Ремонт"),
        .init(id: "brush", symbol: "paintbrush.fill", name: "Покраска"),
        .init(id: "wrench", symbol: "wrench.and.screwdriver.fill", name: "Мастер"),
        .init(id: "team", symbol: "person.3.fill", name: "Бригада"),
        .init(id: "sofa", symbol: "sofa.fill", name: "Мебель"),
        .init(id: "car", symbol: "car.fill", name: "Машина"),
        .init(id: "phone", symbol: "iphone", name: "Телефон"),
        .init(id: "laptop", symbol: "laptopcomputer", name: "Техника"),
        .init(id: "cart", symbol: "cart.fill", name: "Покупки"),
        .init(id: "gift", symbol: "gift.fill", name: "Подарок"),
        .init(id: "plane", symbol: "airplane", name: "Поездка"),
        .init(id: "study", symbol: "graduationcap.fill", name: "Учёба"),
        .init(id: "med", symbol: "cross.case.fill", name: "Лечение"),
        .init(id: "paw", symbol: "pawprint.fill", name: "Питомец"),
        .init(id: "shop", symbol: "storefront.fill", name: "Магазин"),
        .init(id: "cash", symbol: "banknote.fill", name: "Деньги"),
        .init(id: "star", symbol: "star.fill", name: "Другое")
    ]

    /// Значки людей; остальные считаем объектами
    static func isObject(_ id: String) -> Bool { ![letter, "person", "family", "heart"].contains(id) }

    /// Символ значка или nil, если показываем букву
    static func symbol(for id: String) -> String? {
        guard id != letter else { return nil }
        return all.first { $0.id == id }?.symbol
    }
}

/// Аватар: буква или значок на цветном круге
struct DebtAvatar: View {
    let name: String
    let icon: String
    let colorIndex: Int
    var size: CGFloat = 44

    static let palette: [UInt32] = [0x6EA8FF, 0x5EE38A, 0xC99BFF, 0xFFB547, 0xFF8DC4, 0x55E6CF, 0xFFD95A, 0xA2A4FF]

    init(person: DebtPerson, size: CGFloat = 44) {
        name = person.name
        // старые записи: объект — дом, человек — буква
        icon = person.icon.isEmpty ? (person.isObject ? "house" : DebtIcon.letter) : person.icon
        colorIndex = person.colorIndex
        self.size = size
    }

    init(name: String, icon: String, colorIndex: Int, size: CGFloat) {
        self.name = name
        self.icon = icon
        self.colorIndex = colorIndex
        self.size = size
    }

    static func color(name: String, index: Int) -> Color {
        if palette.indices.contains(index) { return Color(hex: palette[index]) }
        let seed = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Color(hex: palette[abs(seed) % palette.count])
    }

    var body: some View {
        let color = Self.color(name: name, index: colorIndex)
        ZStack {
            Circle().fill(TileFill.gradient(color))
            if let symbol = DebtIcon.symbol(for: icon) {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
            } else {
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(.system(size: size * 0.4, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
    }
}

struct DebtPersonRow: View {
    let person: DebtPerson
    let balance: Double
    let due: Date?
    let last: Date?

    var body: some View {
        let soon = due.map { $0.daysFromToday <= 3 } ?? false
        HStack(spacing: 12) {
            DebtAvatar(person: person)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(.body.weight(.medium)).lineLimit(1)
                if let details {
                    Text(details)
                        .font(.footnote)
                        .fontWeight(soon ? .semibold : .regular)
                        .foregroundStyle(soon ? attention : Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            // Кто кому должен, видно по заголовку раздела; у тех, кто в расчёте, сумма не нужна
            if balance != 0 {
                Text(abs(balance).rub)
                    .font(.body.weight(.bold))
                    .foregroundStyle(balance > 0 ? tookColor : gaveColor)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }

    /// Срок возврата, а у тех, кто в расчёте, когда была последняя запись
    private var details: String? {
        if let due { return "до " + due.dayMonth }
        return balance == 0 ? last.map(relativeDayText) : nil
    }
}

// MARK: - Экран человека

/// "сегодня", "вчера", "3 дня назад"
func relativeDayText(_ date: Date) -> String {
    let f = RelativeDateTimeFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateTimeStyle = .named
    f.unitsStyle = .full
    let days = date.daysFromToday
    if days == 0 { return "сегодня" }
    return f.localizedString(from: DateComponents(day: days))
}

private struct EntryDraft: Identifiable {
    let id = UUID()
    let gave: Bool
    let entry: DebtEntry?
}

struct DebtPersonView: View {
    let person: DebtPerson
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \DebtEntry.date, order: .reverse) private var all: [DebtEntry]
    @State private var draft: EntryDraft?
    @State private var confirmSettle = false
    @State private var confirmDelete = false
    @State private var editPerson = false
    @State private var previewURL: URL?

    var body: some View {
        let book = DebtBook(people: [person], entries: all.filter { $0.personID == person.id })
        let list = book.entries(of: person)
        let balance = book.balance(of: person)
        let after = book.runningBalance(of: person)
        let due = book.due(of: person)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summary(balance: balance, due: due)
                if list.isEmpty {
                    EmptyScreen(icon: Image(systemName: "clock.arrow.circlepath"), title: "Записей нет",
                                text: "Запиши первый долг, и здесь появится история", fills: false)
                } else {
                    history(list, after: after)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, dockSpace)
            .animation(.snappy, value: list.count)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if balance != 0 {
                        Button { confirmSettle = true } label: { Label("Закрыть долг", systemImage: "checkmark") }
                    }
                    if !list.isEmpty {
                        ShareLink(item: book.statement(of: person)) {
                            Label("Отправить выписку", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button { editPerson = true } label: { Label("Изменить", systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Удалить с историей", systemImage: "trash")
                    }
                } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("Ещё")
            }
        }
        .sheet(item: $draft) { d in
            DebtEntryEditor(person: person, gave: d.gave, entry: d.entry)
        }
        .sheet(isPresented: $editPerson) { PersonEditor(person: person) }
        .quickLookPreview($previewURL)
        .confirmationDialog("Закрыть долг на \(abs(balance).rub)?", isPresented: $confirmSettle,
                            titleVisibility: .visible) {
            Button(balance > 0 ? "Мне вернули всё" : "Я вернул всё") {
                withAnimation { DebtActions.settle(person, balance: balance, in: ctx) }
            }
        } message: {
            Text("Добавится запись-возврат на весь остаток, баланс станет нулевым.")
        }
        .confirmationDialog("Удалить «\(person.name)» и всю историю?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                DebtActions.delete(person, in: ctx)
                dismiss()
            }
        }
    }

    /// Кто кому должен и два действия, названные по смыслу текущего долга
    private func summary(balance: Double, due: Date?) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(balance > 0 ? "Тебе должны" : balance < 0 ? "Ты должен" : "В расчёте")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(abs(balance).rub)
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(balance > 0 ? tookColor : balance < 0 ? gaveColor : Color.primary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let due {
                        Text((balance > 0 ? "вернуть до " : "отдать до ") + due.dayMonth)
                            .font(.subheadline)
                            .foregroundStyle(due.daysFromToday <= 3 ? attention : Color.secondary)
                    }
                }
                Spacer(minLength: 0)
                DebtAvatar(person: person, size: 48)
            }
            HStack(spacing: 10) {
                // Главное действие гасит долг, второе его увеличивает
                let mainGave = balance <= 0
                CapsuleButton(title: DebtEntry.actionTitle(gave: mainGave, balance: balance), prominent: true) {
                    draft = EntryDraft(gave: mainGave, entry: nil)
                }
                CapsuleButton(title: DebtEntry.actionTitle(gave: !mainGave, balance: balance), prominent: false) {
                    draft = EntryDraft(gave: !mainGave, entry: nil)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(28)
        .animation(.snappy, value: balance)
    }

    private func history(_ list: [DebtEntry], after: [UUID: Double]) -> some View {
        GlassSection(title: "История") {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, e in
                if index > 0 {
                    Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5).padding(.horizontal, 18)
                }
                DebtEntryRow(entry: e, after: after[e.id] ?? 0) { openAttachment(e) }
                    .contentShape(Rectangle())
                    .onTapGesture { draft = EntryDraft(gave: e.gave, entry: e) }
                    .contextMenu {
                        Button { draft = EntryDraft(gave: e.gave, entry: e) } label: {
                            Label("Изменить", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            withAnimation {
                                ctx.delete(e)
                                try? ctx.save()
                                Reminders.refresh(ctx)
                            }
                        } label: { Label("Удалить запись", systemImage: "trash") }
                    }
            }
        }
    }

    /// Открывает фото или PDF через системный просмотр
    private func openAttachment(_ e: DebtEntry) {
        guard let data = e.attachment else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("check-\(e.id.uuidString).\(e.attachmentIsPDF ? "pdf" : "jpg")")
        try? data.write(to: url)
        previewURL = url
    }
}

struct DebtEntryRow: View {
    let entry: DebtEntry
    let after: Double
    let onAttachment: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title).font(.body.weight(.medium))
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            if let data = entry.attachment {
                Button(action: onAttachment) {
                    Group {
                        if !entry.attachmentIsPDF, let img = UIImage(data: data) {
                            Image(uiImage: img).resizable().scaledToFill()
                        } else {
                            ZStack {
                                Color.white.opacity(0.9)
                                Image(systemName: "doc.text.fill").foregroundStyle(.red)
                            }
                        }
                    }
                    .frame(width: 36, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть чек")
            }
            Text(entry.amount.rub)
                .font(.body.weight(.semibold))
                .foregroundStyle(entry.gave ? gaveColor : tookColor)
                .monospacedDigit()
                .fixedSize()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    /// Дата, за что и сколько осталось после возврата
    private var details: String {
        let closed = entry.isReturn && abs(after) < 0.5
        let rest: String
        if !entry.isReturn {
            rest = ""
        } else if closed {
            rest = "долг закрыт"
        } else if entry.gave == (after > 0) {
            // Вернули больше, чем было: долг теперь в другую сторону
            rest = (after > 0 ? "теперь должны тебе " : "теперь ты должен ") + abs(after).rub
        } else {
            rest = "осталось " + abs(after).rub
        }
        let note = closed && entry.note == "долг закрыт" ? "" : entry.note
        return [entry.date.dayMonthSmart, note, rest].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: - Новая запись

struct DebtEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \DebtPerson.name) private var people: [DebtPerson]
    @Query private var allEntries: [DebtEntry]

    let fixedPerson: DebtPerson?
    let entry: DebtEntry?

    @State private var gave: Bool
    @State private var amount: String
    @State private var picked: DebtPerson?
    /// Новый человек. В базу попадает вместе с записью: закрыл форму без сохранения — его нет
    @State private var draft: DebtPerson?
    @State private var note: String
    @State private var date: Date
    /// Срок возврата; nil — без срока
    @State private var due: Date?
    @State private var attachment: Data?
    @State private var isPDF: Bool
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotos = false
    @State private var showCamera = false
    @State private var pickPerson = false
    @State private var createPerson = false
    @State private var showFiles = false
    @State private var confirmDelete = false

    init(person: DebtPerson?, gave: Bool, entry: DebtEntry?) {
        fixedPerson = person
        self.entry = entry
        _gave = State(initialValue: entry?.gave ?? gave)
        _amount = State(initialValue: entry.map { amountText($0.amount) } ?? "")
        _note = State(initialValue: entry?.note ?? "")
        _date = State(initialValue: entry?.date ?? .now)
        _due = State(initialValue: entry?.dueDate)
        _attachment = State(initialValue: entry?.attachment)
        _isPDF = State(initialValue: entry?.attachmentIsPDF ?? false)
    }

    private var color: Color { gave ? gaveColor : tookColor }

    private var person: DebtPerson? { fixedPerson ?? picked }

    /// Баланс до этой записи: плюс — тебе должны
    private var before: Double {
        guard let pid = person?.id else { return 0 }
        let b = allEntries
            .filter { $0.personID == pid && $0.id != entry?.id }
            .reduce(0) { $0 + $1.signed }
        return abs(b) < 0.5 ? 0 : b
    }

    private var directionChosen: Bool { fixedPerson != nil && entry == nil }

    private var title: String {
        if entry != nil { return "Запись" }
        return directionChosen ? DebtEntry.actionTitle(gave: gave, balance: before) : "Новая запись"
    }

    private var isReturn: Bool { DebtEntry.isReturn(gave: gave, balanceBefore: before) }

    /// Весь остаток долга, если запись его возвращает
    private var fullDebt: Double? { isReturn ? (abs(before) * 100).rounded() / 100 : nil }

    private var canSave: Bool {
        parseAmount(amount) != nil && person != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    personRow
                } header: {
                    VStack(spacing: 12) {
                        AmountField(text: $amount, color: color, autofocus: entry == nil)
                            .overlay(alignment: .trailing) { fullDebtButton }
                        // С экрана человека направление уже выбрано кнопкой
                        if !directionChosen {
                            ThemeSegmented(selection: $gave, options: [
                                (true, DebtEntry.actionTitle(gave: true, balance: before)),
                                (false, DebtEntry.actionTitle(gave: false, balance: before))
                            ])
                        }
                    }
                    .amountHeader()
                }
                .glassRows()

                Section {
                    TextField("За что", text: $note)
                        .font(.body.weight(.medium))
                        .frame(minHeight: 32)
                }
                .glassRows()

                Section {
                    DateRow(title: "Дата", date: $date)
                    if !isReturn {
                        OptionalDateRow(title: "Вернуть до", emptyTitle: "Без срока", date: $due, from: date,
                                        suggested: Calendar.current.date(byAdding: .month, value: 1, to: date) ?? date)
                    }
                    attachmentRow
                }
                .glassRows()

                if let entry {
                    Section {
                        Button("Удалить запись", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить запись?", isPresented: $confirmDelete) {
                                Button("Удалить", role: .destructive) {
                                    ctx.delete(entry)
                                    try? ctx.save()
                                    Reminders.refresh(ctx)
                                    dismiss()
                                }
                            }
                    }
                    .glassRows()
                }
            }
            .listSectionSpacing(14)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .tint(accentBlue)
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
            .animation(.snappy, value: isReturn)
            .onChange(of: date) { _, new in
                if let d = due, d < Calendar.current.startOfDay(for: new) { due = Calendar.current.date(byAdding: .month, value: 1, to: new) }
            }
            .sheet(isPresented: $pickPerson) {
                DebtPersonPicker(people: (draft.map { [$0] } ?? []) + people,
                                 book: DebtBook(people: people, entries: allEntries),
                                 selected: picked?.id, newColor: nextColor,
                                 onPick: { p in
                                     withAnimation(.snappy) { picked = p }
                                     pickPerson = false
                                 },
                                 onCreate: { p in
                                     use(new: p)
                                     pickPerson = false
                                 })
            }
            .sheet(isPresented: $createPerson) {
                PersonEditor(color: nextColor) { p in
                    use(new: p)
                    createPerson = false
                }
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        attachment = compressedPhoto(img)
                        isPDF = false
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in
                    attachment = compressedPhoto(img)
                    isPDF = false
                }
                .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.pdf, .image]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
                    attachment = data
                    isPDF = true
                } else if let img = UIImage(data: data) {
                    attachment = compressedPhoto(img)
                    isPDF = false
                }
            }
        }
    }

    /// Подставляет весь долг. Лежит поверх поля суммы, поэтому высота формы не меняется;
    /// когда сумма уже введена целиком, кнопка не нужна
    private var fullDebtButton: some View {
        ZStack {
            if let fullDebt, parseAmount(amount) != fullDebt {
                Button { amount = amountText(fullDebt) } label: {
                    VStack(spacing: 1) {
                        Text("Весь долг").font(.caption2.weight(.medium)).opacity(0.8)
                        Text(fullDebt.rub).font(.subheadline.weight(.bold)).monospacedDigit()
                    }
                    .lineLimit(1)
                    .foregroundStyle(color)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(Capsule().fill(color.opacity(0.16)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Подставить весь долг, \(fullDebt.rub)")
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .padding(.trailing, 14)
        .animation(.snappy(duration: 0.25), value: amount)
        .animation(.snappy(duration: 0.25), value: fullDebt)
    }

    /// Кто: значок и имя. Нажатие открывает список; если выбирать не из кого, сразу создание
    @ViewBuilder
    private var personRow: some View {
        if let fixedPerson {
            HStack(spacing: 12) {
                DebtAvatar(person: fixedPerson, size: 38)
                Text(fixedPerson.name).font(.body.weight(.medium)).lineLimit(1)
            }
        } else {
            Button {
                hideKeyboard()
                if people.isEmpty && draft == nil { createPerson = true } else { pickPerson = true }
            } label: {
                HStack(spacing: 12) {
                    if let picked {
                        DebtAvatar(person: picked, size: 38)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(.white.opacity(0.1)))
                    }
                    Text(picked?.name ?? "Кто")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(picked.map { "Кто, \($0.name)" } ?? "Кто, не выбрано")
        }
    }

    /// Цвета новых людей идут по кругу, чтобы соседи в списке отличались
    private var nextColor: Int { people.count % DebtAvatar.palette.count }

    /// Если такое имя уже есть, берём существующего человека, а не заводим второго
    private func use(new p: DebtPerson) {
        let same = people.first {
            $0.name.trimmingCharacters(in: .whitespaces).localizedCaseInsensitiveCompare(p.name) == .orderedSame
        }
        withAnimation(.snappy) {
            if same == nil { draft = p }
            picked = same ?? p
        }
    }

    private var attachmentRow: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Камера", systemImage: "camera") }
            }
            Button { showPhotos = true } label: { Label("Фото", systemImage: "photo") }
            Button { showFiles = true } label: { Label("Файл", systemImage: "doc") }
            if attachment != nil {
                Button(role: .destructive) {
                    withAnimation(.snappy) {
                        attachment = nil
                        photoItem = nil
                    }
                } label: { Label("Убрать", systemImage: "trash") }
            }
        } label: {
            ValueRow(title: "Фото или чек", value: attachment == nil ? "Нет" : isPDF ? "PDF" : "Фото")
        }
        .buttonStyle(.plain)
    }

    private func save() {
        guard let value = parseAmount(amount), let person else { return }
        let isReturn = self.isReturn
        if person === draft { ctx.insert(person) }
        let pid = person.id
        let text = note.trimmingCharacters(in: .whitespaces)
        let e = entry ?? DebtEntry(personID: pid, amount: value, gave: gave, isReturn: isReturn, date: date, note: text)
        e.personID = pid
        e.amount = value
        e.gave = gave
        e.isReturn = isReturn
        e.date = date
        e.note = text
        e.dueDate = isReturn ? nil : due?.noon
        e.attachment = attachment
        e.attachmentIsPDF = attachment != nil && isPDF
        if entry == nil { ctx.insert(e) }
        try? ctx.save()
        Reminders.refresh(ctx)
        dismiss()
    }
}

// MARK: - Выбор человека

/// Кто: сначала те, с кем долг не закрыт, потом остальные; внутри — кто встречался недавно.
/// Нажал — выбрал, окно закрылось
private struct DebtPersonPicker: View {
    @Environment(\.dismiss) private var dismiss
    let people: [DebtPerson]
    let book: DebtBook
    let selected: UUID?
    let newColor: Int
    let onPick: (DebtPerson) -> Void
    let onCreate: (DebtPerson) -> Void
    @State private var search = ""
    @State private var create = false

    private var sorted: [DebtPerson] {
        people
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            .map { (person: $0, open: book.balance(of: $0) != 0, last: book.lastDate(of: $0) ?? $0.createdAt) }
            .sorted { $0.open != $1.open ? $0.open : $0.last > $1.last }
            .map(\.person)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if people.count > 10 { DebtSearchField(text: $search) }
                    VStack(spacing: 2) {
                    Button { create = true } label: {
                        row(name: "Новый", balance: 0, selected: false) {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .semibold))
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(.white.opacity(0.1)))
                        }
                    }
                    .buttonStyle(.plain)
                    ForEach(sorted) { p in
                        Button { onPick(p) } label: {
                            row(name: p.name, balance: book.balance(of: p), selected: p.id == selected) {
                                DebtAvatar(person: p, size: 40)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(p.id == selected ? .isSelected : [])
                    }
                    }
                    .padding(6)
                    .card(26)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle("Кто")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
            .sheet(isPresented: $create) { PersonEditor(color: newColor, onCreate: onCreate) }
        }
        .presentationDetents([.medium, .large])
    }

    private func row<Icon: View>(name: String, balance: Double, selected: Bool,
                                 @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 12) {
            icon()
            Text(name).font(.body.weight(.medium)).lineLimit(1)
            Spacer(minLength: 8)
            if balance != 0 {
                Text(abs(balance).rub)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(balance > 0 ? tookColor : gaveColor)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .foregroundStyle(Color.primary)
        .padding(.horizontal, 10)
        .frame(height: 58)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(selected ? accentBlue.opacity(0.25) : .clear))
        .contentShape(Rectangle())
    }
}

// MARK: - Человек: создание и редактирование

struct PersonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    let person: DebtPerson?
    /// Получает нового человека и закрывает окно; в базу его добавляет тот, кто открыл
    private let onCreate: (DebtPerson) -> Void
    @State private var name: String
    @State private var icon: String
    @State private var colorIndex: Int
    @FocusState private var nameFocused: Bool

    init(color: Int, onCreate: @escaping (DebtPerson) -> Void) {
        person = nil
        self.onCreate = onCreate
        _name = State(initialValue: "")
        _icon = State(initialValue: DebtIcon.letter)
        _colorIndex = State(initialValue: color)
    }

    init(person: DebtPerson) {
        self.person = person
        onCreate = { _ in }
        let n = person.name
        _name = State(initialValue: n)
        let legacy = person.isObject ? "house" : DebtIcon.letter
        _icon = State(initialValue: person.icon.isEmpty ? legacy : person.icon)
        // цвет по имени фиксируем, чтобы он не прыгал при наборе
        let seed = n.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        let idx = person.colorIndex
        _colorIndex = State(initialValue: DebtAvatar.palette.indices.contains(idx)
                            ? idx : abs(seed) % DebtAvatar.palette.count)
    }

    private var color: Color { DebtAvatar.color(name: name, index: colorIndex) }
    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        DebtAvatar(name: trimmed.isEmpty ? "?" : trimmed, icon: icon, colorIndex: colorIndex, size: 38)
                            .animation(.snappy, value: icon)
                        TextField("Имя или название", text: $name)
                            .font(.body.weight(.medium))
                            .focused($nameFocused)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 60)
                    .card(24)

                    PersonLookPicker(name: trimmed, icon: $icon, colorIndex: $colorIndex)
                }
                .padding(.top, 8)
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .onAppear { if person == nil { nameFocused = true } }
            .navigationTitle(person == nil ? "Новый" : "Изменить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .tint(color)
                        .disabled(trimmed.isEmpty)
                        .accessibilityLabel("Сохранить")
                }
            }
        }
    }

    private func save() {
        let p = person ?? DebtPerson(name: trimmed)
        p.name = trimmed
        p.icon = icon
        p.colorIndex = colorIndex
        p.isObject = DebtIcon.isObject(icon)
        guard person != nil else { return onCreate(p) }
        try? ctx.save()
        dismiss()
    }
}

/// Выбор цвета и значка человека или объекта
struct PersonLookPicker: View {
    let name: String
    @Binding var icon: String
    @Binding var colorIndex: Int
    var icons: [DebtIcon] = DebtIcon.all

    private var color: Color { DebtAvatar.color(name: name, index: colorIndex) }
    private var trimmed: String { name }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ForEach(DebtAvatar.palette.indices, id: \.self) { i in
                    let c = Color(hex: DebtAvatar.palette[i])
                    Button { withAnimation(.snappy) { colorIndex = i } } label: {
                        Circle().fill(c)
                            .frame(width: 30, height: 30)
                            .padding(3)
                            .overlay(Circle().strokeBorder(i == colorIndex ? c : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Цвет \(i + 1)")
                    .accessibilityAddTraits(i == colorIndex ? .isSelected : [])
                    if i < DebtAvatar.palette.count - 1 { Spacer(minLength: 0) }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .card(24)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(icons) { item in
                    let on = item.id == icon
                    Button { withAnimation(.snappy) { icon = item.id } } label: {
                        Group {
                            if item.id == DebtIcon.letter {
                                Text(String((trimmed.isEmpty ? "А" : trimmed).prefix(1)).uppercased())
                                    .font(.system(size: 18, weight: .bold))
                            } else {
                                Image(systemName: item.symbol).font(.system(size: 18, weight: .semibold))
                            }
                        }
                        .foregroundStyle(on ? color : Color.white.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(on ? color.opacity(0.22) : Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(on ? color : .clear, lineWidth: 2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.name)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(12)
            .card(24)
        }
    }
}

// MARK: - Камера

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
