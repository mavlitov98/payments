import SwiftUI
import SwiftData
import PhotosUI

/// Что открыть в форме «Отложить»
private struct DepositDraft: Identifiable {
    let id = UUID()
    var goal: Goal?
    var withdraw = false
    var amount: Double?
    var entry: GoalEntry?
}

// MARK: - Раздел «Цели»

struct GoalsView: View {
    @Environment(\.tabTap) private var tabTap
    @Query private var goals: [Goal]
    @Query private var entries: [GoalEntry]
    @State private var path = NavigationPath()

    /// Отложено на незакрытые цели
    private var saved: Double {
        let open = Set(goals.filter { $0.closedAt == nil }.map(\.id))
        return max(0, entries.filter { open.contains($0.goalID) }.reduce(0) { $0 + $1.amount })
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ScreenHeader(subtitle: goals.isEmpty ? "Пока без целей" : "Всего \(saved.rubWhole)", title: "Цели")
                    SavingsContent()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, dockSpace)
            }
            .rootScroll()
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Goal.self) { GoalDetailView(goal: $0) }
        }
        .preference(key: NestedPageKey.self, value: !path.isEmpty)
        .onChange(of: tabTap) { path = NavigationPath() }
    }
}

struct SavingsContent: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.addNew) private var addNew
    @Query private var goals: [Goal]
    @Query private var entries: [GoalEntry]
    @Query private var payments: [Payment]
    @Query private var records: [PaymentRecord]
    @Query(sort: \Income.day) private var incomes: [Income]
    @Query private var expenses: [Expense]
    // Перерисоваться, когда в настройках меняют долю или балансировку
    @AppStorage(SavingsBook.shareKey) private var share = SavingsBook.defaultShare
    @AppStorage("balanceLoad") private var balance = true
    @State private var draft: DepositDraft?
    @State private var editing: Goal?
    @State private var deleting: Goal?
    @State private var showIncomes = false

    var body: some View {
        let book = SavingsBook(goals: goals, entries: entries, ledger: Ledger(payments: payments, records: records),
                               incomes: incomes, expenses: expenses)
        let active = book.active

        VStack(alignment: .leading, spacing: 16) {
            if active.isEmpty {
                EmptyScreen(icon: Image("EmptySavings"),
                            title: book.closed.isEmpty ? "На что копим?" : "Все цели куплены",
                            text: "Добавь цель с фото и ссылкой, а я посчитаю, сколько откладывать и когда накопится",
                            button: "Добавить цель",
                            fills: book.closed.isEmpty) { addNew() }
            } else {
                if !book.hasIncomes {
                    IncomePromptCard(text: "Посчитаю, сколько откладывать и когда накопится") { showIncomes = true }
                }

                ForEach(active) { g in
                    NavigationLink(value: g) {
                        GoalCard(goal: g, book: book)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { menu(g, book) }
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
            }

            if !book.closed.isEmpty {
                GlassSection(title: "Куплено") {
                    ForEach(Array(book.closed.enumerated()), id: \.element.id) { i, g in
                        if i > 0 { RowDivider() }
                        NavigationLink(value: g) {
                            HStack(spacing: 12) {
                                GoalIcon(goal: g, size: 40)
                                Text(g.title).font(.body.weight(.medium)).lineLimit(1)
                                Spacer(minLength: 8)
                                Label(g.closedAt?.dayMonth ?? "", systemImage: "checkmark.seal.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .animation(.snappy, value: goals.count)
        .animation(.snappy, value: entries.count)
        .animation(.snappy, value: active.map(\.id))
        .sheet(item: $draft) { DepositEditor(draft: $0) }
        .sheet(item: $editing) { GoalEditor(goal: $0) }
        .sheet(isPresented: $showIncomes) { IncomesEditor() }
        .confirmationDialog("Удалить «\(deleting?.title ?? "")»?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { g in
            Button("Удалить с историей", role: .destructive) {
                withAnimation(.snappy) { GoalActions.delete(g, in: ctx) }
            }
        }
    }

    @ViewBuilder
    private func menu(_ g: Goal, _ book: SavingsBook) -> some View {
        if !book.isReady(g) {
            Button { draft = DepositDraft(goal: g, amount: book.planned(g)) } label: { Label("Отложить", systemImage: "plus") }
        }
        if let url = g.url {
            Link(destination: url) { Label("Открыть в магазине", systemImage: "link") }
        }
        Button { editing = g } label: { Label("Изменить", systemImage: "pencil") }
        Button(role: .destructive) { deleting = g } label: { Label("Удалить", systemImage: "trash") }
    }
}

/// Главная подсказка раздела: сколько отложить с дохода и на что
/// Кнопка во всю ширину, как на пустых экранах
struct CapsuleButton: View {
    let title: String
    let prominent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(prominent ? AppTheme.current.onAccent : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Capsule().fill(prominent ? accentBlue : .white.opacity(0.11)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct GoalBar: View {
    let ratio: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14))
                Capsule().fill(accentBlue)
                    .frame(width: ratio > 0 ? max(height, geo.size.width * ratio) : 0)
            }
        }
        .frame(height: height)
        .animation(.snappy, value: ratio)
        .accessibilityHidden(true)
    }
}

/// Фото цели; пока его нет — плитка со значком
struct GoalPhoto: View {
    let goal: Goal
    var size: CGFloat = 52

    private static let cache = NSCache<NSString, UIImage>()

    /// Раскодированное фото: карточки перерисовываются при анимациях, повторно не декодируем
    static func image(_ goal: Goal) -> UIImage? {
        guard let data = goal.photo else { return nil }
        // Начало у всех JPEG одинаковое, поэтому отличаем фото по размеру и концу файла
        let key = "\(goal.id.uuidString)-\(data.count)-\(Data(data.suffix(64)).hashValue)" as NSString
        if let ready = cache.object(forKey: key) { return ready }
        guard let raw = UIImage(data: data) else { return nil }
        let img = raw.preparingForDisplay() ?? raw
        cache.setObject(img, forKey: key)
        return img
    }

    var body: some View {
        if let img = Self.image(goal) {
            WholePhoto(image: img)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
                .accessibilityHidden(true)
        } else {
            GoalIcon(goal: goal, size: size)
        }
    }
}

/// Значок цели для списка: фото видно только внутри цели
private struct GoalIcon: View {
    let goal: Goal
    var size: CGFloat = 52

    var body: some View {
        SymbolTile(symbol: goal.isJar ? "banknote.fill" : "bag.fill",
                   color: goal.isJar ? Tint.green : accentBlue, size: size)
    }
}

/// Фото целиком, без обрезки. Поля по краям заполняет размытое продолжение того же фото:
/// у снимка товара на белом фоне они просто белые
private struct WholePhoto: View {
    let image: UIImage

    var body: some View {
        Color.clear
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.low)
                    .scaledToFill()
                    .blur(radius: 20, opaque: true)
            }
            .overlay { Image(uiImage: image).resizable().scaledToFit() }
            .clipped()
    }
}

/// Фото во всю ширину, высота по его пропорциям: от квадрата до 2:1.
/// Одинаково выглядит в цели и в её редактировании
private struct WidePhoto: View {
    let image: UIImage

    private var ratio: CGFloat {
        guard image.size.height > 0 else { return 1.6 }
        return min(max(image.size.width / image.size.height, 1), 2)
    }

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay { WholePhoto(image: image) }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }
}

private struct GoalCard: View {
    let goal: Goal
    let book: SavingsBook

    private var ready: Bool { book.isReady(goal) }

    private var term: String {
        if ready { return "можно покупать" }
        return book.forecasts[goal.id]?.finish?.inMonth ?? ""
    }

    var body: some View {
        HStack(spacing: 14) {
            GoalIcon(goal: goal)
            info
        }
        .padding(16)
        .card(26)
        .contentShape(Rectangle())
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(goal.title).font(.headline).lineLimit(1)
                Spacer(minLength: 8)
                Text(goal.isJar ? book.saved(goal).rubWhole : "\(Int((book.ratio(goal) * 100).rounded(.down)))%")
                    .font(.headline)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            Text("\(goal.priority.title) приоритет")
                .font(.footnote)
                .foregroundStyle(goal.priority == .high ? accentBlue : Color.secondary)
            if !goal.isJar {
                GoalBar(ratio: book.ratio(goal))
                HStack(spacing: 8) {
                    Text("\(book.saved(goal).rubWholeNumber) из \(goal.target.rubWhole)")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Spacer(minLength: 4)
                    Text(book.lateness(goal) == nil ? term : "не успеваешь")
                        .foregroundStyle(ready ? Color.green : book.lateness(goal) == nil ? Color.secondary : attention)
                        .fontWeight(ready ? .semibold : .regular)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
    }
}

// MARK: - Экран цели

struct GoalDetailView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    let goal: Goal
    @Query private var goals: [Goal]
    @Query(sort: \GoalEntry.date, order: .reverse) private var entries: [GoalEntry]
    @Query private var payments: [Payment]
    @Query private var records: [PaymentRecord]
    @Query(sort: \Income.day) private var incomes: [Income]
    @Query private var expenses: [Expense]
    @State private var draft: DepositDraft?
    @State private var editing = false
    @State private var confirmDelete = false

    init(goal: Goal) { self.goal = goal }

    var body: some View {
        let book = SavingsBook(goals: goals, entries: entries, ledger: Ledger(payments: payments, records: records),
                               incomes: incomes, expenses: expenses)
        let list = entries.filter { $0.goalID == goal.id }

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                cover
                progress(book)
                if goal.closedAt == nil { GoalPlan(goal: goal, book: book) }
                if !list.isEmpty { history(list) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, dockSpace)
            .animation(.snappy, value: list.count)
            .animation(.snappy, value: goal.priorityRaw)
            .animation(.snappy, value: goal.closedAt)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .navigationTitle(goal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editing = true } label: { Label("Изменить", systemImage: "pencil") }
                    if goal.closedAt != nil {
                        Button { withAnimation(.snappy) { GoalActions.setClosed(goal, false, in: ctx) } } label: {
                            Label("Вернуть в цели", systemImage: "arrow.uturn.backward")
                        }
                    }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Удалить с историей", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Действия")
            }
        }
        .confirmationDialog("Удалить «\(goal.title)» с историей?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                dismiss()
                GoalActions.delete(goal, in: ctx)
            }
        }
        .sheet(item: $draft) { DepositEditor(draft: $0) }
        .sheet(isPresented: $editing) { GoalEditor(goal: goal) }
    }

    private func progress(_ book: SavingsBook) -> some View {
        let ready = book.isReady(goal)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.closedAt != nil ? "Куплено" : ready ? "Можно покупать"
                         : goal.isJar ? "Накоплено" : "Накоплено из \(goal.target.rubWhole)")
                        .font(.subheadline)
                        .foregroundStyle(ready || goal.closedAt != nil ? Color.green : Color.secondary)
                    Text(book.saved(goal).rubWhole)
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 8)
                if !goal.isJar {
                    Text("\(Int((book.ratio(goal) * 100).rounded(.down)))%")
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            if !goal.isJar {
                GoalBar(ratio: book.ratio(goal), height: 8)
            }
            if goal.closedAt == nil {
                HStack(spacing: 10) {
                    if ready {
                        CapsuleButton(title: "Куплено", prominent: true) {
                            withAnimation(.snappy) { GoalActions.setClosed(goal, true, in: ctx) }
                        }
                    } else {
                        CapsuleButton(title: "Отложить", prominent: true) {
                            draft = DepositDraft(goal: goal, amount: book.planned(goal))
                        }
                    }
                    if book.saved(goal) > 0 {
                        CapsuleButton(title: "Снять", prominent: false) {
                            draft = DepositDraft(goal: goal, withdraw: true)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(28)
    }

    /// Фото и ссылка на магазин одним блоком; нет одного из них — остаётся другое
    @ViewBuilder
    private var cover: some View {
        let img = GoalPhoto.image(goal)
        if img != nil || goal.url != nil {
            VStack(spacing: 0) {
                if let img { WidePhoto(image: img) }
                if let url = goal.url { shop(url) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .card(26)
        }
    }

    private func shop(_ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                Image(systemName: "link").foregroundStyle(accentBlue)
                Text("Открыть в магазине").font(.body.weight(.medium))
                Spacer(minLength: 8)
                Text((url.host() ?? "").replacingOccurrences(of: "www.", with: ""))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var thinLine: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5).padding(.leading, 18)
    }

    private func history(_ list: [GoalEntry]) -> some View {
        GlassSection(title: "История") {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                if i > 0 { thinLine }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.isInitial ? "Уже было" : e.amount < 0 ? "Снял" : e.isExtra ? "Сверх плана" : "Отложил").font(.body.weight(.medium))
                        Text(e.date.dayMonth).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text((e.amount < 0 ? "−" : "+") + abs(e.amount).rub)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(e.amount < 0 ? moneyOut : tookColor)
                        .monospacedDigit()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .onTapGesture { draft = DepositDraft(goal: goal, withdraw: e.amount < 0, entry: e) }
                .contextMenu {
                    Button { draft = DepositDraft(goal: goal, withdraw: e.amount < 0, entry: e) } label: {
                        Label("Изменить", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        withAnimation(.snappy) { GoalActions.delete(e, in: ctx) }
                    } label: { Label("Удалить запись", systemImage: "trash") }
                }
            }
        }
    }
}

// MARK: - Отложить или снять

private struct DepositEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var goals: [Goal]
    @Query private var entries: [GoalEntry]

    let draft: DepositDraft
    @State private var amount: String
    private let goalID: UUID?
    @State private var date: Date
    @State private var isExtra: Bool
    @State private var confirmDelete = false

    init(draft: DepositDraft) {
        self.draft = draft
        _amount = State(initialValue: (draft.entry.map { abs($0.amount) } ?? draft.amount).map(amountText) ?? "")
        goalID = draft.goal?.id
        _date = State(initialValue: draft.entry?.date ?? .now)
        _isExtra = State(initialValue: draft.entry?.isExtra ?? false)
    }

    /// Сумма по плану, которую подставили в новую запись
    private var suggested: String { draft.entry == nil ? draft.amount.map(amountText) ?? "" : "" }

    private var goal: Goal? { goals.first { $0.id == goalID } }

    /// Накоплено без этой записи
    private var before: Double {
        entries.filter { $0.goalID == goalID && $0.id != draft.entry?.id }.reduce(0) { $0 + $1.amount }
    }

    private var after: Double { before + (parseAmount(amount) ?? 0) * (draft.withdraw ? -1 : 1) }
    private var canSave: Bool { goal != nil && parseAmount(amount) != nil && after > -0.5 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let goal { goalRow(goal) }
                } header: {
                    AmountField(text: $amount, color: draft.withdraw ? moneyOut : tookColor,
                                autofocus: draft.entry == nil)
                        .amountHeader()
                }
                .glassRows()

                Section {
                    DateRow(title: "Дата", date: $date, until: .now)
                    if !draft.withdraw && draft.entry?.isInitial != true {
                        MenuRow(title: "Взнос", selection: $isExtra,
                                options: [(value: false, title: "По плану"), (value: true, title: "Сверх плана")])
                            .onChange(of: isExtra) { _, extra in
                                // Сумма по плану к подарку не относится
                                if extra && amount == groupedAmount(suggested) { amount = "" }
                                else if !extra && amount.isEmpty { amount = suggested }
                            }
                    }
                }
                .glassRows()

                if let entry = draft.entry {
                    Section {
                        Button("Удалить запись", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить запись?", isPresented: $confirmDelete) {
                                Button("Удалить", role: .destructive) {
                                    GoalActions.delete(entry, in: ctx)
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
            .navigationTitle(draft.entry != nil ? "Запись" : draft.withdraw ? "Снять" : "Отложить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
        }
        .tint(AppTheme.current.accent)
    }

    /// Сколько будет в цели после этой записи
    private func goalRow(_ goal: Goal) -> some View {
        let short = after < -0.5
        let have = max(0, after)
        let text: String = short ? "Есть только \(max(0, before).rubWhole)" : goal.isJar ? have.rubWhole : have.rubWholeNumber
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                GoalPhoto(goal: goal, size: 38)
                Text(goal.title).font(.body.weight(.medium)).lineLimit(1)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Text(text)
                        .fontWeight(.semibold)
                        .foregroundStyle(short ? attention : .white)
                        .contentTransition(.numericText())
                    if !goal.isJar && !short {
                        Text("из \(goal.target.rubWhole)").foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
            }
            if !goal.isJar {
                GoalBar(ratio: goal.target > 0 ? min(1, max(0, after) / goal.target) : 0)
            }
        }
        .padding(.vertical, 4)
        .animation(.snappy, value: after)
    }

    private func save() {
        guard let goalID, let value = parseAmount(amount) else { return }
        let signed = draft.withdraw ? -value : value
        withAnimation(.snappy) {
            if let e = draft.entry {
                e.amount = signed
                e.date = date
                e.isExtra = isExtra
            } else {
                ctx.insert(GoalEntry(goalID: goalID, amount: signed, date: date, isExtra: isExtra))
            }
            GoalActions.finish(ctx)
        }
        dismiss()
    }
}

// MARK: - Новая цель

struct GoalEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx

    let goal: Goal?
    @State private var isJar: Bool
    @State private var title: String
    @State private var target: String
    @State private var link: String
    @State private var initial = ""
    @State private var priority: GoalPriority
    /// Нужно к этому дню; nil — не важно
    @State private var deadline: Date?
    @State private var photo: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var book: SavingsBook?
    @State private var draftID: UUID

    init(goal: Goal?) {
        self.goal = goal
        _isJar = State(initialValue: goal?.isJar ?? false)
        _title = State(initialValue: goal?.title ?? "")
        _target = State(initialValue: goal.flatMap { $0.isJar ? nil : amountText($0.target) } ?? "")
        _link = State(initialValue: goal?.link ?? "")
        _priority = State(initialValue: goal?.priority ?? .normal)
        _deadline = State(initialValue: goal?.deadline)
        _photo = State(initialValue: goal?.photo)
        _draftID = State(initialValue: goal?.id ?? UUID())
    }

    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkText: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkBroken: Bool { !isJar && !linkText.isEmpty && shopURL(linkText) == nil }
    private var canSave: Bool { !name.isEmpty && (isJar || parseAmount(target) != nil) && !linkBroken }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        if photo == nil {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                Image(systemName: "camera.fill")
                                    .font(.body)
                                    .foregroundStyle(accentBlue)
                                    .frame(width: 38, height: 38)
                                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(accentBlue.opacity(0.18)))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Добавить фото")
                        }
                        TextField("Название", text: $title)
                            .font(.body.weight(.medium))
                            .frame(minHeight: 38)
                    }
                } header: {
                    VStack(spacing: 14) {
                        ThemeSegmented(selection: $isJar,
                                       options: [(value: false, title: "Покупка"), (value: true, title: "Копилка")])
                        photoBlock
                        // Крупное поле остаётся на месте в обоих режимах, меняется только его смысл
                        if !isJar || goal == nil {
                            AmountField(title: isJar ? "Уже накоплено" : "Сколько стоит",
                                        text: isJar ? $initial : $target, autofocus: goal == nil)
                                .transition(.opacity)
                        }
                    }
                    .amountHeader()
                }
                .glassRows()

                Section {
                    if !isJar {
                        OptionalDateRow(title: "К дате", emptyTitle: "Не важно", date: $deadline,
                                        from: min(.now, deadline ?? .now), suggested: Date.now.addingMonths(6))
                    }
                    MenuRow(title: "Приоритет", selection: $priority,
                            options: GoalPriority.allCases.map { (value: $0, title: $0.title) })
                    if !isJar {
                        if goal == nil {
                            NumberRow(title: "Уже накоплено", text: $initial, unit: "₽")
                        }
                        LinkRow(title: "Ссылка", text: $link)
                    }
                }
                .glassRows()

                if let book, let finish = finishDate(book) {
                    let late = isLate(finish)
                    Section {
                        HStack {
                            Text("Накопишь")
                            Spacer(minLength: 12)
                            Text(finish.inMonth)
                                .fontWeight(.semibold)
                                .foregroundStyle(late ? attention : accentBlue)
                                .contentTransition(.numericText())
                        }
                        .frame(minHeight: 32)
                        .animation(.snappy, value: finish)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(late ? "Позже нужной даты" : "")
                    }
                    .glassRows()
                }
            }
            .listSectionSpacing(14)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .animation(.snappy, value: isJar)
            .navigationTitle(goal == nil ? "Новая цель" : "Цель")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onAppear { if book == nil { book = SavingsBook.load(ctx) } }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data), let small = compressedPhoto(img) {
                        withAnimation(.snappy) { photo = small }
                    }
                }
            }
        }
    }

    /// Фото того же размера, что и внутри цели; пока его нет, места не занимает
    @ViewBuilder
    private var photoBlock: some View {
        if let photo, let img = UIImage(data: photo) {
            WidePhoto(image: img)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $photoItem, matching: .images) { photoButton("camera.fill") }
                            .accessibilityLabel("Сменить фото")
                        Button {
                            withAnimation(.snappy) { self.photo = nil }
                            photoItem = nil
                        } label: { photoButton("trash.fill") }
                            .accessibilityLabel("Убрать фото")
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                }
                .transition(.opacity)
        }
    }

    private func photoButton(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.black.opacity(0.62)))
            .contentShape(Circle())
    }

    private func finishDate(_ book: SavingsBook) -> Date? {
        guard !isJar, let price = parseAmount(target) else { return nil }
        let saved = goal.map { book.saved($0) } ?? parseAmount(initial) ?? 0
        return book.preview(id: draftID, target: price, saved: saved, priority: priority,
                            fixed: goal.flatMap { $0.isFixed ? $0.fixedAmount : nil },
                            created: goal?.createdAt ?? .now)?.finish
    }

    private func isLate(_ finish: Date) -> Bool {
        guard let deadline else { return false }
        return finish > Calendar.current.startOfDay(for: deadline)
    }

    private func save() {
        withAnimation(.snappy) {
            let g = goal ?? Goal(title: name, target: 0)
            g.title = name
            g.target = isJar ? 0 : parseAmount(target) ?? 0
            g.link = isJar ? "" : linkText
            g.priorityRaw = priority.rawValue
            g.deadline = isJar ? nil : deadline?.noon
            g.photo = photo
            if goal == nil {
                ctx.insert(g)
                if let have = parseAmount(initial) {
                    ctx.insert(GoalEntry(goalID: g.id, amount: have, isInitial: true))
                }
            }
            GoalActions.finish(ctx)
        }
        dismiss()
    }
}
