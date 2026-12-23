import SwiftUI
import SwiftData
import PhotosUI

/// Что открыть в форме «Отложить»
private struct DepositDraft: Identifiable {
    let id = UUID()
    var goal: Goal?
    var withdraw = false
    var amount: Double?
    var slotKey = ""
    var entry: GoalEntry?
}

// MARK: - Раздел «Накопления»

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
        let featured = active.first { $0.photo != nil && !book.isReady($0) }

        VStack(alignment: .leading, spacing: 16) {
            if active.isEmpty {
                EmptyScreen(icon: Image("EmptySavings"),
                            title: book.closed.isEmpty ? "На что копим?" : "Все цели куплены",
                            text: "Добавь цель с фото и ссылкой, а я посчитаю, сколько откладывать и когда накопится",
                            button: "Добавить цель",
                            fills: book.closed.isEmpty,
                            reserved: 216) { addNew() }
            } else {
                if !book.hasIncomes {
                    IncomePromptCard(text: "Посчитаю, сколько откладывать и когда накопится") { showIncomes = true }
                } else if let hint = book.hint {
                    HintCard(hint: hint, book: book,
                             onApply: { withAnimation(.snappy) { GoalActions.apply(hint, in: ctx) } },
                             onOther: {
                                 draft = DepositDraft(goal: goals.first { $0.id == hint.parts.first?.goalID },
                                                      amount: hint.amount, slotKey: hint.slot.key)
                             })
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                }

                ForEach(active) { g in
                    NavigationLink(value: g) {
                        GoalCard(goal: g, book: book, large: g.id == featured?.id)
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
                                GoalPhoto(goal: g, size: 40)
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
            Button { draft = DepositDraft(goal: g) } label: { Label("Отложить", systemImage: "plus") }
        }
        if let url = g.url {
            Link(destination: url) { Label("Открыть в магазине", systemImage: "link") }
        }
        Button { editing = g } label: { Label("Изменить", systemImage: "pencil") }
        Button(role: .destructive) { deleting = g } label: { Label("Удалить", systemImage: "trash") }
    }
}

/// Главная подсказка раздела: сколько отложить с дохода и на что
private struct HintCard: View {
    let hint: SavingsHint
    let book: SavingsBook
    let onApply: () -> Void
    let onOther: () -> Void

    private var title: String {
        switch hint.kind {
        case .skip: return "В этот раз не откладывай"
        case .upcoming where hint.amount <= 0: return "С этого дохода лучше не откладывать"
        case .upcoming: return "Отложить \(hint.amount.rubWhole) \(book.purpose(hint.parts))"
        case .now:
            if let usual = hint.usual { return "Отложи \(hint.amount.rubWhole) вместо \(usual.rubWhole)" }
            return "Отложи \(hint.amount.rubWhole) \(book.purpose(hint.parts))"
        }
    }

    private var reason: String {
        if hint.difference > 0 { return "Потратил на \(hint.difference.rubWhole) меньше обычного" }
        if hint.difference < 0 { return "Потратил на \((-hint.difference).rubWhole) больше обычного" }
        if let b = hint.budget, b.free > 0 {
            return "После платежей останется \(b.free.rubWhole), до \(b.until.dayMonth) на жизнь уйдёт около \(b.spending.rubWhole)"
                + (b.reserve >= 100 ? ". Ещё \(b.reserve.rubWhole) придержи: со следующего дохода не хватит" : "")
        }
        if hint.kind == .skip || hint.amount <= 0 { return "После платежей останется только на жизнь" }
        return "Платежи и обычные траты уже вычтены"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(hint.slot.name), \(hint.slot.date.dayMonth)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
            Text(reason)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // Несколько целей: видно, сколько достанется каждой
            if hint.parts.count > 1 || (hint.usual != nil && !hint.parts.isEmpty) {
                VStack(spacing: 6) {
                    ForEach(hint.parts, id: \.goalID) { p in
                        HStack {
                            Text(book.title(p.goalID)).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(p.amount.rubWhole).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.top, 6)
            }

            if book.isRough {
                Text("Расчёт приблизительный: трат записано меньше чем за два месяца")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if hint.kind == .now {
                HStack(spacing: 10) {
                    CapsuleButton(title: "Отложил", prominent: true, action: onApply)
                    CapsuleButton(title: "Другая сумма", prominent: false, action: onOther)
                }
                .padding(.top, 10)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(28)
    }
}

/// Кнопка во всю ширину, как на пустых экранах
private struct CapsuleButton: View {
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
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
                .accessibilityHidden(true)
        } else {
            SymbolTile(symbol: goal.isJar ? "banknote.fill" : "bag.fill",
                       color: goal.isJar ? Tint.green : accentBlue, size: size)
        }
    }
}

/// Фото во всю ширину
private struct WidePhoto: View {
    let image: UIImage
    let height: CGFloat
    let radius: CGFloat

    var body: some View {
        Color.clear
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }
}

private struct GoalCard: View {
    let goal: Goal
    let book: SavingsBook
    let large: Bool

    private var ready: Bool { book.isReady(goal) }

    private var term: String {
        if ready { return "можно покупать" }
        return book.forecasts[goal.id]?.finish?.inMonth ?? ""
    }

    var body: some View {
        if large, let img = GoalPhoto.image(goal) {
            VStack(alignment: .leading, spacing: 14) {
                WidePhoto(image: img, height: 150, radius: 18)
                info.padding(.horizontal, 8)
            }
            .padding(10)
            .padding(.bottom, 8)
            .card(26)
            .contentShape(Rectangle())
        } else {
            HStack(spacing: 14) {
                GoalPhoto(goal: goal)
                info
            }
            .padding(16)
            .card(26)
            .contentShape(Rectangle())
        }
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
            Text(goal.isJar ? "Без цели и срока" : "\(goal.priority.title) приоритет")
                .font(.footnote)
                .foregroundStyle(!goal.isJar && goal.priority == .high ? accentBlue : Color.secondary)
            if !goal.isJar {
                GoalBar(ratio: book.ratio(goal))
                HStack(spacing: 8) {
                    Text("\(book.saved(goal).rubWholeNumber) из \(goal.target.rubWhole)")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Spacer(minLength: 4)
                    Text(book.lateness(goal) == nil ? term : "не успеваешь")
                        .foregroundStyle(ready ? Color.green : book.lateness(goal) == nil ? Color.secondary : moneyOut)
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
                if let img = GoalPhoto.image(goal) {
                    WidePhoto(image: img, height: 220, radius: 26)
                }
                progress(book)
                if let url = goal.url { shop(url) }
                if let late = book.lateness(goal) { warning(late) }
                if goal.closedAt == nil { plan(book) }
                if !list.isEmpty { history(list) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .animation(.snappy, value: list.count)
            .animation(.snappy, value: goal.priorityRaw)
            .animation(.snappy, value: goal.closedAt)
        }
        .scrollIndicators(.hidden)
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
                    Text(goal.closedAt != nil ? "Куплено" : ready ? "Можно покупать" : "Накоплено")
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
                HStack {
                    Text("из \(goal.target.rubWhole)")
                    Spacer()
                    if !ready && goal.closedAt == nil {
                        Text("осталось \(book.left(goal).rubWhole)").contentTransition(.numericText())
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            if goal.closedAt == nil {
                HStack(spacing: 10) {
                    if ready {
                        CapsuleButton(title: "Куплено", prominent: true) {
                            withAnimation(.snappy) { GoalActions.setClosed(goal, true, in: ctx) }
                        }
                    } else {
                        CapsuleButton(title: "Отложить", prominent: true) { draft = DepositDraft(goal: goal) }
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
            .card(22)
        }
        .buttonStyle(.plain)
    }

    private func warning(_ late: (perIncome: Double?, raiseHelps: Bool)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("К \(goal.deadline?.dayMonth ?? "") не успеваешь", systemImage: "clock")
                .font(.body.weight(.semibold))
                .foregroundStyle(moneyOut)
            if let per = late.perIncome {
                Text("Чтобы успеть, нужно откладывать по \(per.rubWhole) с каждого дохода")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if late.raiseHelps {
                CapsuleButton(title: "Поднять приоритет и успеть", prominent: false) {
                    withAnimation(.snappy) { GoalActions.raisePriority(goal, in: ctx) }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(24)
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    @ViewBuilder
    private func plan(_ book: SavingsBook) -> some View {
        let f = book.forecasts[goal.id]
        GlassSection(title: "План") {
            VStack(spacing: 0) {
                if let f, let start = f.start {
                    ForEach(f.parts, id: \.slot.key) { part in
                        planRow("\(part.slot.name), \(part.slot.date.dayMonth)", part.amount.rubWhole)
                        thinLine
                    }
                    if start.daysFromToday > 31 {
                        planRow("Начнёшь копить", start.dayMonth)
                        thinLine
                    }
                }
                if !goal.isJar && !book.isReady(goal) {
                    planRow("Накопишь", f?.finish.map(Self.dateText) ?? "пока не посчитать")
                    thinLine
                }
                if let deadline = goal.deadline {
                    planRow("Нужно к", Self.dateText(deadline))
                    thinLine
                }
                planRow("Приоритет", goal.priority.title)
            }
        }
    }

    private static func dateText(_ d: Date) -> String {
        Calendar.current.isDate(d, equalTo: .now, toGranularity: .year) || d.daysFromToday < 300
            ? d.dayMonth : d.monthTitle
    }

    private var thinLine: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5).padding(.leading, 18)
    }

    private func planRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).fontWeight(.semibold).monospacedDigit().contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func history(_ list: [GoalEntry]) -> some View {
        GlassSection(title: "История") {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                if i > 0 { thinLine }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.isInitial ? "Уже было" : e.amount < 0 ? "Снял" : "Отложил").font(.body.weight(.medium))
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
    @State private var goalID: UUID?
    @State private var date: Date
    @State private var confirmDelete = false

    init(draft: DepositDraft) {
        self.draft = draft
        _amount = State(initialValue: (draft.entry.map { abs($0.amount) } ?? draft.amount).map(amountText) ?? "")
        _goalID = State(initialValue: draft.goal?.id)
        _date = State(initialValue: draft.entry?.date ?? .now)
    }

    private var goal: Goal? { goals.first { $0.id == goalID } }

    /// Накоплено без этой записи
    private var before: Double {
        entries.filter { $0.goalID == goalID && $0.id != draft.entry?.id }.reduce(0) { $0 + $1.amount }
    }

    private var after: Double { before + (parseAmount(amount) ?? 0) * (draft.withdraw ? -1 : 1) }
    private var canSave: Bool { goal != nil && parseAmount(amount) != nil && after > -0.5 }

    var body: some View {
        let open = goals.filter { $0.closedAt == nil || $0.id == goalID }.sorted { $0.createdAt < $1.createdAt }
        NavigationStack {
            Form {
                Section {
                    if draft.slotKey.isEmpty {
                        if let goal {
                            HStack(spacing: 12) {
                                GoalPhoto(goal: goal, size: 34)
                                Text(goal.title).font(.body.weight(.medium)).lineLimit(1)
                            }
                        }
                    } else {
                        Picker("На что", selection: $goalID) {
                            ForEach(open) { Text($0.title).tag(UUID?.some($0.id)) }
                        }
                    }
                    DatePicker("Дата", selection: $date, in: ...Date.now, displayedComponents: .date)
                } header: {
                    AmountField(text: $amount, color: draft.withdraw ? moneyOut : tookColor).amountHeader()
                } footer: {
                    if let goal {
                        Text(after < -0.5 ? "Накоплено только \(max(0, before).rubWhole)"
                             : "Будет \(max(0, after).rubWhole)" + (goal.isJar ? "" : " из \(goal.target.rubWhole)"))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(.snappy, value: after)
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
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let goalID, let value = parseAmount(amount) else { return }
        let signed = draft.withdraw ? -value : value
        withAnimation(.snappy) {
            if let e = draft.entry {
                e.amount = signed
                e.date = date
            } else {
                ctx.insert(GoalEntry(goalID: goalID, amount: signed, date: date, slotKey: draft.slotKey))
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
    @State private var hasDeadline: Bool
    @State private var deadline: Date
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
        _hasDeadline = State(initialValue: goal?.deadline != nil)
        _deadline = State(initialValue: goal?.deadline ?? Date.now.addingMonths(6))
        _photo = State(initialValue: goal?.photo)
        _draftID = State(initialValue: goal?.id ?? UUID())
    }

    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkText: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkBroken: Bool { !linkText.isEmpty && shopURL(linkText) == nil }
    private var canSave: Bool { !name.isEmpty && (isJar || parseAmount(target) != nil) && !linkBroken }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    photoBlock
                        .listRowInsets(EdgeInsets())
                }
                .glassRows()

                Section {
                    TextField(isJar ? "Название, например подушка" : "Название, например телевизор", text: $title)
                        .font(.body.weight(.medium))
                    if !isJar {
                        TextField("Ссылка на покупку", text: $link)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                } header: {
                    VStack(spacing: 12) {
                        ThemeSegmented(selection: $isJar,
                                       options: [(value: false, title: "Покупка"), (value: true, title: "Копилка")])
                        // Крупное поле остаётся на месте в обоих режимах, меняется только его смысл
                        if !isJar || goal == nil {
                            AmountField(title: isJar ? "Уже накоплено" : "Сколько стоит",
                                        text: isJar ? $initial : $target)
                                .transition(.opacity)
                        }
                        if !isJar, goal == nil {
                            SmallAmountField(title: "Уже накоплено", text: $initial, unit: "₽")
                                .transition(.opacity)
                        }
                    }
                    .amountHeader()
                } footer: {
                    if linkBroken { Text("Не похоже на ссылку").foregroundStyle(moneyOut) }
                }
                .glassRows()

                Section {
                    if !isJar {
                        Toggle("Нужно к дате", isOn: $hasDeadline.animation(.snappy))
                        if hasDeadline {
                            DatePicker("Дата", selection: $deadline, in: Date.now..., displayedComponents: .date)
                        }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Приоритет").font(.headline).foregroundStyle(.primary).padding(.horizontal, 4)
                        ThemeSegmented(selection: $priority,
                                       options: GoalPriority.allCases.map { (value: $0, title: $0.title) })
                    }
                    .amountHeader()
                } footer: {
                    Text(isJar ? "Копилки пополняются после всех покупок"
                               : "Деньги сначала идут на цели с высоким приоритетом")
                }
                .glassRows()

                if let book, let month = book.month {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Можно откладывать").font(.subheadline).foregroundStyle(.secondary)
                            Text("\(month.saving.rubWhole) в месяц")
                                .font(.title2.weight(.bold))
                                .monospacedDigit()
                            Text("Доходы \(month.income.rubWhole) − платежи \(month.payments.rubWhole) − траты \(month.spending.rubWhole). Часть остатка оставляю про запас.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let text = outcome(book) {
                                Text(text)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isLate(book) ? moneyOut : accentBlue)
                                    .contentTransition(.numericText())
                                    .padding(.top, 4)
                            }
                        }
                        .padding(.vertical, 6)
                        .animation(.snappy, value: outcome(book))
                    }
                    .glassRows()
                }
            }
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

    @ViewBuilder
    private var photoBlock: some View {
        if let photo, let img = UIImage(data: photo) {
            WidePhoto(image: img, height: 170, radius: 0)
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $photoItem, matching: .images) { photoLabel("Сменить фото", "camera") }
                        Button {
                            withAnimation(.snappy) { self.photo = nil }
                            photoItem = nil
                        } label: { photoLabel(nil, "trash") }
                            .accessibilityLabel("Убрать фото")
                    }
                    .buttonStyle(.borderless)
                    .padding(12)
                }
        } else {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Добавить фото", systemImage: "photo.on.rectangle")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
        }
    }

    private func photoLabel(_ text: String?, _ symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            if let text { Text(text) }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Capsule().fill(.black.opacity(0.65)))
    }

    private func finishDate(_ book: SavingsBook) -> Date? {
        guard !isJar, let price = parseAmount(target) else { return nil }
        let saved = goal.map { book.saved($0) } ?? parseAmount(initial) ?? 0
        return book.preview(id: draftID, target: price, saved: saved, priority: priority,
                            created: goal?.createdAt ?? .now)?.finish
    }

    private func isLate(_ book: SavingsBook) -> Bool {
        guard hasDeadline, let finish = finishDate(book) else { return false }
        return finish > Calendar.current.startOfDay(for: deadline)
    }

    private func outcome(_ book: SavingsBook) -> String? {
        guard let finish = finishDate(book) else { return nil }
        return isLate(book) ? "Накопишь только \(finish.inMonth)" : "Накопишь \(finish.inMonth)"
    }

    private func save() {
        withAnimation(.snappy) {
            let g = goal ?? Goal(title: name, target: 0)
            g.title = name
            g.target = isJar ? 0 : parseAmount(target) ?? 0
            g.link = isJar ? "" : linkText
            g.priorityRaw = priority.rawValue
            g.deadline = !isJar && hasDeadline ? deadline.noon : nil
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
