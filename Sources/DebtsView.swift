import SwiftUI
import SwiftData
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

let gaveColor = Color(hex: 0xFFC266)   // дал — деньги ушли
let tookColor = Color(hex: 0x7EE2A0)   // взял — деньги пришли

// MARK: - Вкладка «Долги»

struct DebtsView: View {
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
        let toMeSum = people.reduce(0) { $0 + max(0, book.balance(of: $1)) }
        let iOweSum = people.reduce(0) { $0 + max(0, -book.balance(of: $1)) }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(subtitle: people.isEmpty ? "Пока никого" : "\(people.count) в списке",
                                 title: "Долги")

                    HStack(spacing: 10) {
                        TotalCard(title: "Мне должны", amount: toMeSum, color: tookColor,
                                  symbol: "arrow.down.left", count: people.filter { book.balance(of: $0) > 0 }.count)
                        TotalCard(title: "Я должен", amount: iOweSum, color: gaveColor,
                                  symbol: "arrow.up.right", count: people.filter { book.balance(of: $0) < 0 }.count)
                    }

                    if people.count > 6 {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Поиск", text: $search)
                            if !search.isEmpty {
                                Button { search = "" } label: {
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

                    if people.isEmpty {
                        EmptyCard(symbol: "arrow.left.arrow.right",
                                  title: "Долгов нет",
                                  text: "Нажми + внизу, чтобы записать, кому дал или у кого взял. Импорт из «Должка» — в настройках.")
                    }
                    if !owedToMe.isEmpty {
                        GlassSection(title: "Должны мне") { personRows(owedToMe, book) }
                    }
                    if !iOwe.isEmpty {
                        GlassSection(title: "Я должен") { personRows(iOwe, book) }
                    }
                    if !settled.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                withAnimation(.snappy) { showSettled.toggle() }
                            } label: {
                                HStack {
                                    Text("В расчёте").font(.title3.weight(.semibold))
                                    Text("\(settled.count)").font(.title3).foregroundStyle(.secondary)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .rotationEffect(.degrees(showSettled ? 180 : 0))
                                }
                                .padding(.horizontal, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if showSettled {
                                VStack(spacing: 0) { personRows(settled, book) }
                                    .padding(.vertical, 4)
                                    .card(26)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DebtPerson.self) { DebtPersonView(person: $0) }
        }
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

struct TotalCard: View {
    let title: String
    let amount: Double
    let color: Color
    let symbol: String
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .labelStyle(TintedIconLabel(color: color))
            Text(amount.rubWhole)
                .font(.title2.weight(.bold))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(count == 0 ? "никто" : "\(count) \(ruPeople(count))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(24)
    }
}

struct TintedIconLabel: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(color).fontWeight(.bold)
            configuration.title
        }
    }
}

func ruPeople(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "человека" }
    return "человек"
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

    static let palette: [UInt32] = [0x5B95FF, 0x34C759, 0xBF5AF2, 0xFF9F0A, 0xFF5A8A, 0x30D5C8, 0xFFD60A, 0x8E9CFF]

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
            Circle().fill(color.opacity(0.28))
            if let symbol = DebtIcon.symbol(for: icon) {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(color)
            } else {
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(color)
            }
        }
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
                Group {
                    if let due {
                        Text((balance > 0 ? "вернуть до " : "отдать до ") + due.dayMonth)
                            .foregroundStyle(soon ? Color.orange : Color.secondary)
                            .fontWeight(soon ? .semibold : .regular)
                    } else if let last {
                        Text(relativeDayText(last))
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.footnote)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(balance == 0 ? "0 ₽" : abs(balance).rub)
                    .font(.body.weight(.bold))
                    .foregroundStyle(balance > 0 ? tookColor : balance < 0 ? gaveColor : Color.secondary)
                    .monospacedDigit()
                Text(balance > 0 ? "должны тебе" : balance < 0 ? "ты должен" : "в расчёте")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

// MARK: - Экран человека

private struct MonthGroup: Identifiable {
    let month: Date
    let items: [DebtEntry]
    var id: Date { month }
}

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
        let months = Dictionary(grouping: list) { $0.date.startOfMonth }
            .map { MonthGroup(month: $0.key, items: $0.value) }
            .sorted { $0.month > $1.month }

        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    DebtAvatar(person: person, size: 72)
                    Text(person.name).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    if let first = list.last?.date {
                        Text("в записях с \(first.dayMonth)").font(.footnote).foregroundStyle(.secondary)
                    }
                }

                VStack(spacing: 6) {
                    Text(balance > 0 ? "Тебе должны" : balance < 0 ? "Ты должен" : "В расчёте")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(abs(balance).rubWhole)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(balance > 0 ? tookColor : balance < 0 ? gaveColor : Color.primary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if let due {
                        Label((balance > 0 ? "вернуть до " : "отдать до ") + due.dayMonth, systemImage: "clock")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xFFC266))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .card(26)

                HStack(spacing: 10) {
                    bigButton("Дать", balance > 0 ? "одолжить ещё" : balance < 0 ? "отдать долг" : "дать в долг",
                              "arrow.up.right", gaveColor) { draft = EntryDraft(gave: true, entry: nil) }
                    bigButton("Взять", balance > 0 ? "тебе вернули" : balance < 0 ? "занять ещё" : "взять в долг",
                              "arrow.down.left", tookColor) { draft = EntryDraft(gave: false, entry: nil) }
                }

                HStack(spacing: 10) {
                    Button { confirmSettle = true } label: {
                        Label("Закрыть долг", systemImage: "checkmark")
                            .frame(maxWidth: .infinity).frame(height: 46)
                    }
                    .disabled(balance == 0)
                    ShareLink(item: book.statement(of: person)) {
                        Label("Выписка", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity).frame(height: 46)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.85))
                .background {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.07))
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.07))
                    }
                }

                if list.isEmpty {
                    EmptyCard(symbol: "clock.arrow.circlepath", title: "Записей нет",
                              text: "Нажми «Дать» или «Взять», чтобы начать историю")
                }
                ForEach(months) { month in
                    GlassSection(title: month.month.monthTitle) {
                        ForEach(Array(month.items.enumerated()), id: \.element.id) { index, e in
                            if index > 0 { RowDivider() }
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
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .animation(.snappy, value: list.count)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editPerson = true } label: { Label("Изменить", systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Удалить со всей историей", systemImage: "trash")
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

    private func bigButton(_ title: String, _ hint: String, _ symbol: String, _ color: Color,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(color.opacity(0.2)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.weight(.bold))
                    Text(hint).font(.caption.weight(.medium)).opacity(0.75).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 74)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(color.opacity(0.16)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(color.opacity(0.3), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(hint)")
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
        let color = entry.gave ? gaveColor : tookColor
        let details = [
            entry.note,
            entry.dueDate.map { "вернуть до \($0.dayMonthShort)" } ?? "",
            after == 0 ? "в расчёте" : (entry.isReturn ? "осталось " : "стало ") + abs(after).rubWhole
        ].filter { !$0.isEmpty }.joined(separator: ", ")

        HStack(spacing: 12) {
            ZStack {
                Circle().fill(color.opacity(0.2))
                Image(systemName: entry.gave ? "arrow.up.right" : "arrow.down.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(color)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.subheadline.weight(.semibold))
                Text(details)
                    .font(.caption)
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
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.amount.rub)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(color)
                    .monospacedDigit()
                Text(entry.date.dayMonthShort).font(.caption2).foregroundStyle(.secondary)
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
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
    @State private var personID: UUID?
    @State private var newName = ""
    @State private var newIcon = DebtIcon.letter
    @State private var newColor = 0
    @State private var note: String
    @State private var date: Date
    @State private var hasDue: Bool
    @State private var due: Date
    @State private var attachment: Data?
    @State private var isPDF: Bool
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var confirmDelete = false

    init(person: DebtPerson?, gave: Bool, entry: DebtEntry?) {
        fixedPerson = person
        self.entry = entry
        _gave = State(initialValue: entry?.gave ?? gave)
        _amount = State(initialValue: entry.map { amountText($0.amount) } ?? "")
        _personID = State(initialValue: person?.id)
        _note = State(initialValue: entry?.note ?? "")
        _date = State(initialValue: entry?.date ?? .now)
        _hasDue = State(initialValue: entry?.dueDate != nil)
        _due = State(initialValue: entry?.dueDate ?? Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now)
        _attachment = State(initialValue: entry?.attachment)
        _isPDF = State(initialValue: entry?.attachmentIsPDF ?? false)
    }

    private var color: Color { gave ? gaveColor : tookColor }

    private var currentPersonID: UUID? { fixedPerson?.id ?? personID }

    /// Баланс до этой записи: плюс — тебе должны
    private var before: Double {
        guard let pid = currentPersonID else { return 0 }
        let b = allEntries
            .filter { $0.personID == pid && $0.id != entry?.id }
            .reduce(0) { $0 + $1.signed }
        return abs(b) < 0.5 ? 0 : b
    }

    private var isReturn: Bool { DebtEntry.isReturn(gave: gave, balanceBefore: before) }

    private var headline: String {
        switch (gave, isReturn) {
        case (true, false): "Ты даёшь в долг"
        case (true, true): "Ты возвращаешь долг"
        case (false, false): "Ты берёшь в долг"
        case (false, true): "Тебе возвращают долг"
        }
    }

    private func stateText(_ b: Double) -> String {
        b > 0.5 ? "тебе должны \(b.rubWhole)" : b < -0.5 ? "ты должен \((-b).rubWhole)" : "в расчёте"
    }

    /// «Было … Станет …»
    private var resultText: String {
        let after = before + (gave ? 1 : -1) * (parseAmount(amount) ?? 0)
        return "Было: \(stateText(before)). Станет: \(stateText(after))."
    }

    private var canSave: Bool {
        parseAmount(amount) != nil
            && (fixedPerson != nil || personID != nil || !newName.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 10) {
                        directionButton(true, "Дать", "деньги уходят от тебя", "arrow.up.right", gaveColor)
                        directionButton(false, "Взять", "деньги приходят к тебе", "arrow.down.left", tookColor)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                    VStack(spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("0", text: $amount)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(.system(size: 44, weight: .bold))
                                .foregroundStyle(color)
                                .fixedSize()
                            Text("₽").font(.title).foregroundStyle(.secondary)
                        }
                        VStack(spacing: 3) {
                            Text(headline).font(.subheadline.weight(.semibold))
                            Text(resultText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color.opacity(0.1)))
                        .contentTransition(.numericText())
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 4, trailing: 0))
                }

                Section {
                    if let fixedPerson {
                        HStack {
                            Text("Кто")
                            Spacer()
                            DebtAvatar(person: fixedPerson, size: 26)
                            Text(fixedPerson.name).fontWeight(.semibold)
                        }
                    } else {
                        Picker("Кто", selection: $personID) {
                            Text("Новый человек").tag(UUID?.none)
                            ForEach(people) { p in Text(p.name).tag(UUID?.some(p.id)) }
                        }
                        if personID == nil {
                            TextField("Имя или объект, например «Ремонт кухни»", text: $newName)
                            NavigationLink {
                                ScrollView {
                                    PersonLookPicker(name: newName.trimmingCharacters(in: .whitespaces),
                                                     icon: $newIcon, colorIndex: $newColor)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 12)
                                }
                                .background(AppBackground())
                                .navigationTitle("Значок и цвет")
                                .navigationBarTitleDisplayMode(.inline)
                            } label: {
                                HStack {
                                    Text("Значок и цвет")
                                    Spacer()
                                    DebtAvatar(name: newName.isEmpty ? "?" : newName, icon: newIcon,
                                               colorIndex: newColor, size: 28)
                                }
                            }
                        }
                    }
                    TextField("За что (необязательно)", text: $note)
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                }
                .glassRows()

                if !isReturn {
                    Section {
                        Toggle("Вернуть до", isOn: $hasDue.animation(.snappy))
                        if hasDue {
                            DatePicker("Срок", selection: $due, in: date..., displayedComponents: .date)
                        }
                    } footer: {
                        Text(hasDue ? "Напомню в \(Reminders.hour):00 в день срока." : "Без срока возврата.")
                    }
                    .glassRows()
                }

                Section("Фото или чек") {
                    if let attachment {
                        HStack(spacing: 12) {
                            Group {
                                if !isPDF, let img = UIImage(data: attachment) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                } else {
                                    ZStack {
                                        Color.white.opacity(0.9)
                                        Image(systemName: "doc.text.fill").foregroundStyle(.red)
                                    }
                                }
                            }
                            .frame(width: 48, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text(isPDF ? "PDF-файл" : "Фото").foregroundStyle(.secondary)
                            Spacer()
                            Button(role: .destructive) {
                                withAnimation { self.attachment = nil }
                            } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Убрать вложение")
                        }
                    }
                    HStack(spacing: 8) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            attachButton("Камера", "camera") { showCamera = true }
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            attachLabel("Фото", "photo")
                        }
                        .buttonStyle(.borderless)
                        attachButton("Файл", "doc") { showFiles = true }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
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
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(entry == nil ? "Новая запись" : "Запись")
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
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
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

    private func directionButton(_ value: Bool, _ title: String, _ hint: String,
                                 _ symbol: String, _ tint: Color) -> some View {
        let on = gave == value
        return Button {
            withAnimation(.snappy) { gave = value }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: symbol)
                    .font(.title3.weight(.bold))
                Text(hint).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(on ? tint : Color.white.opacity(0.75))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 84)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(on ? tint.opacity(0.16) : Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(on ? tint : Color.white.opacity(0.08), lineWidth: on ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func attachLabel(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 18))
            Text(title).font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white.opacity(0.85))
        .frame(maxWidth: .infinity)
        .frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(.white.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .contentShape(Rectangle())
    }

    private func attachButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { attachLabel(title, symbol) }
            .buttonStyle(.borderless)
    }

    private func save() {
        guard let value = parseAmount(amount) else { return }
        var pid = fixedPerson?.id ?? personID
        if pid == nil {
            let name = newName.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return }
            let p = DebtPerson(name: name, isObject: DebtIcon.isObject(newIcon))
            p.icon = newIcon
            p.colorIndex = newColor
            ctx.insert(p)
            pid = p.id
        }
        guard let pid else { return }
        let text = note.trimmingCharacters(in: .whitespaces)
        let isReturn = self.isReturn
        let e = entry ?? DebtEntry(personID: pid, amount: value, gave: gave, isReturn: isReturn, date: date, note: text)
        e.personID = pid
        e.amount = value
        e.gave = gave
        e.isReturn = isReturn
        e.date = date
        e.note = text
        e.dueDate = (!isReturn && hasDue) ? due.noon : nil
        e.attachment = attachment
        e.attachmentIsPDF = attachment != nil && isPDF
        if entry == nil { ctx.insert(e) }
        try? ctx.save()
        Reminders.refresh(ctx)
        dismiss()
    }
}

// MARK: - Человек: создание и редактирование

struct PersonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    let person: DebtPerson?
    @State private var name: String
    @State private var icon: String
    @State private var colorIndex: Int

    init(person: DebtPerson?) {
        self.person = person
        let n = person?.name ?? ""
        _name = State(initialValue: n)
        let legacy = (person?.isObject ?? false) ? "house" : DebtIcon.letter
        _icon = State(initialValue: person.map { $0.icon.isEmpty ? legacy : $0.icon } ?? DebtIcon.letter)
        // цвет по имени фиксируем, чтобы он не прыгал при наборе
        let seed = n.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        let idx = person?.colorIndex ?? -1
        _colorIndex = State(initialValue: DebtAvatar.palette.indices.contains(idx)
                            ? idx : (n.isEmpty ? 0 : abs(seed) % DebtAvatar.palette.count))
    }

    private var color: Color { DebtAvatar.color(name: name, index: colorIndex) }
    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    DebtAvatar(name: trimmed.isEmpty ? "?" : trimmed, icon: icon, colorIndex: colorIndex, size: 92)
                        .animation(.snappy, value: icon)
                        .padding(.top, 4)

                    TextField("Имя или название", text: $name)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)
                        .card(18)

                    PersonLookPicker(name: trimmed, icon: $icon, colorIndex: $colorIndex)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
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
        if person == nil { ctx.insert(p) }
        try? ctx.save()
        dismiss()
    }
}

/// Выбор цвета и значка человека или объекта
struct PersonLookPicker: View {
    let name: String
    @Binding var icon: String
    @Binding var colorIndex: Int

    private var color: Color { DebtAvatar.color(name: name, index: colorIndex) }
    private var trimmed: String { name }

    var body: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Цвет").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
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
                .card(18)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Значок").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(DebtIcon.all) { item in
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
                .card(22)
                Text(icon == DebtIcon.letter ? "Первая буква имени, как у контакта"
                     : (DebtIcon.all.first { $0.id == icon }?.name ?? ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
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
