import SwiftUI
import SwiftData

struct ExpensesView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.addNew) private var addNew
    @Query(sort: \Expense.date, order: .reverse) private var all: [Expense]
    @Query private var visits: [ServiceVisit]
    @Binding var month: Date
    @State private var editing: Expense?
    @State private var editingVisit: ServiceVisit?
    /// Что выбрано на графике и в фильтрах; nil — всё
    @State private var pickedDay: Int?
    @State private var pickedCategory: ExpenseCategory?

    /// Трата за обслуживание машины открывается вместе с работами и пробегом
    private func edit(_ e: Expense) {
        if let visit = visits.first(where: { $0.expenseID == e.id }) { editingVisit = visit } else { editing = e }
    }

    private var items: [Expense] {
        all.filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
    }
    private struct Day: Identifiable {
        let day: Date
        let list: [Expense]
        var id: Date { day }
        var sum: Double { list.reduce(0) { $0 + $1.amount } }
    }
    /// Категории месяца, от самой крупной
    private func categories(_ items: [Expense]) -> [ExpenseCategory] {
        var sums: [ExpenseCategory: Double] = [:]
        for e in items { sums[e.category, default: 0] += e.amount }
        return sums.keys.sorted { (a: ExpenseCategory, b: ExpenseCategory) -> Bool in
            let x = sums[a] ?? 0, y = sums[b] ?? 0
            return x == y ? a.rawValue < b.rawValue : x > y
        }
    }
    private func dayNumber(_ e: Expense) -> Int { Calendar.current.component(.day, from: e.date) }
    private func daySums(_ items: [Expense]) -> [Double] {
        var sums = Array(repeating: 0.0, count: Calendar.current.range(of: .day, in: .month, for: month)?.count ?? 31)
        for e in items where sums.indices.contains(dayNumber(e) - 1) { sums[dayNumber(e) - 1] += e.amount }
        return sums
    }
    private func days(_ items: [Expense]) -> [Day] {
        Dictionary(grouping: items, by: { Calendar.current.startOfDay(for: $0.date) })
            .sorted { $0.key > $1.key }
            .map { Day(day: $0.key, list: $0.value) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ScreenHeader(subtitle: month.monthTitle, title: "Расходы", month: $month)
                    expenses
                }
                .padding(.horizontal, 20)
                .padding(.bottom, dockSpace)
            }
            .rootScroll()
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
        .onChange(of: month) {
            pickedDay = nil
            pickedCategory = nil
        }
        .sheet(item: $editing) { ExpenseEditor(expense: $0) }
        .sheet(item: $editingVisit) { VisitEditor(visit: $0) }
    }

    private var expenses: some View {
        let items = self.items
        let categories = self.categories(items)
        let options: [(value: ExpenseCategory?, title: String)] =
            [(value: nil, title: "Все")] + categories.map { (value: Optional($0), title: $0.title) }
        // Последнюю трату категории или дня могли удалить: тогда показываем всё
        let category = pickedCategory.flatMap { categories.contains($0) ? $0 : nil }
        let ofCategory = items.filter { category == nil || $0.category == category }
        let sums = daySums(ofCategory)
        let day = pickedDay.flatMap { sums.indices.contains($0 - 1) && sums[$0 - 1] > 0 ? $0 : nil }
        return VStack(alignment: .leading, spacing: 22) {
            if items.isEmpty {
                empty
            } else {
                ExpenseSummary(month: month, category: category?.title ?? "", sums: sums,
                               day: Binding { day } set: { pickedDay = $0 })
                ScrollingChips(selection: Binding { category } set: {
                    pickedCategory = $0
                    pickedDay = nil
                }, options: options, tab: .expenses)
            }

            ForEach(days(ofCategory.filter { day == nil || dayNumber($0) == day })) { group in
                GlassSection(title: group.day.dayHeader, trailing: group.sum.rub,
                             trailingFont: .body.weight(.semibold)) {
                    ForEach(Array(group.list.enumerated()), id: \.element.id) { index, e in
                        if index > 0 { RowDivider() }
                        ExpenseRow(expense: e)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                            .onTapGesture { edit(e) }
                            .contextMenu {
                                Button { edit(e) } label: { Label("Изменить", systemImage: "pencil") }
                                Button(role: .destructive) {
                                    withAnimation { ctx.delete(e) }
                                } label: { Label("Удалить", systemImage: "trash") }
                            }
                    }
                }
            }
        }
    }

    /// Записывать траты можно только в текущий месяц, из других предлагаем вернуться
    @ViewBuilder
    private var empty: some View {
        let current = Date.now.startOfMonth
        if Calendar.current.isDate(month, equalTo: current, toGranularity: .month) {
            EmptyScreen(icon: Image("EmptyExpenses"),
                        title: "В \(month.monthPrepositional) трат нет",
                        text: "Запиши первую, и здесь появится, на что уходят деньги",
                        button: "Записать расход") { addNew() }
        } else {
            let future = month > current
            EmptyScreen(icon: Image("EmptyExpenses"),
                        title: future ? "\(month.monthName) ещё не начался" : "В \(month.monthPrepositional) трат нет",
                        text: future ? "Здесь будут траты за этот месяц" : "За этот месяц ничего не записано",
                        button: "Вернуться в \(current.monthName.lowercased())",
                        prominent: false) {
                withAnimation(.snappy) { month = current }
            }
        }
    }
}

struct ExpenseRow: View {
    let expense: Expense

    private var details: String {
        [expense.odometer?.km ?? "", expense.note].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: expense.category.symbol, color: expense.category.color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(expense.category.title).font(.body.weight(.medium))
                if !details.isEmpty {
                    Text(details)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(expense.amount.rub)
                .foregroundStyle(moneyOut)
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct ExpenseEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx

    let expense: Expense?

    @State private var amount: String
    @State private var category: ExpenseCategory
    @State private var date: Date
    @State private var note: String
    /// Категория выбрана вручную (или в виджете): по комментарию больше не подбираем
    @State private var categoryByHand: Bool
    @State private var km: String
    /// Пробег до этой заправки: от него считается «+460 км»
    @State private var lastKm: Double?
    @State private var frequent: [ExpenseCategory] = []
    @State private var showAll = false
    @State private var confirmDelete = false

    init(expense: Expense?, category: ExpenseCategory? = nil) {
        self.expense = expense
        _amount = State(initialValue: expense.map { amountText($0.amount) } ?? "")
        _category = State(initialValue: expense?.category ?? category ?? .groceries)
        _date = State(initialValue: expense?.date ?? .now)
        _note = State(initialValue: expense?.note ?? "")
        _categoryByHand = State(initialValue: expense != nil || category != nil)
        _km = State(initialValue: expense?.odometer.map(amountText) ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    categoryGrid
                } header: {
                    AmountField(text: $amount, color: moneyOut, autofocus: expense == nil).amountHeader()
                }
                .glassRows()

                if category == .fuel {
                    Section {
                        NumberRow(title: "Пробег", placeholder: lastKm?.rubWholeNumber ?? "0", text: $km, unit: "км",
                                  note: kmNote.text, noteColor: kmNote.color)
                    }
                    .glassRows()
                }

                Section {
                    TextField("Комментарий", text: $note)
                        .font(.body.weight(.medium))
                        .frame(minHeight: 32)
                }
                .glassRows()

                Section {
                    DateRow(title: "Дата", date: $date)
                }
                .glassRows()

                if let expense {
                    Section {
                        Button("Удалить расход", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить расход?", isPresented: $confirmDelete) {
                                Button("Удалить", role: .destructive) {
                                    ctx.delete(expense)
                                    dismiss()
                                }
                            }
                    }
                    .glassRows()
                }
            }
            .listSectionSpacing(14)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle(expense == nil ? "Новый расход" : "Расход")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if frequent.isEmpty { frequent = loadFrequent() }
                loadLastKm()
            }
            .onChange(of: note) { _, new in
                guard !categoryByHand, let raw = IconGuess.expense(for: new),
                      let guess = ExpenseCategory(rawValue: raw), guess != category else { return }
                withAnimation(.snappy) { select(guess) }
            }
            .sheet(isPresented: $showAll) {
                ExpenseCategoryPicker(selected: category) { c in
                    categoryByHand = true
                    withAnimation(.snappy) { select(c) }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(parseAmount(amount) == nil)
                        .accessibilityLabel("Сохранить")
                }
            }
        }
    }

    /// Сколько проехали с прошлой записи. Меньше прошлого — похоже на опечатку
    private var kmNote: (text: String, color: Color) {
        guard let value = parseAmount(km), let lastKm, value != lastKm else { return ("", accentBlue) }
        let diff = value - lastKm
        return ((diff > 0 ? "+" : "−") + abs(diff).km, diff > 0 ? accentBlue : attention)
    }

    private func loadLastKm() {
        // Своё показание не считаем: иначе правка сравнивалась бы сама с собой
        let before = CarBook.load(ctx).odometer.readings.filter { $0.date < (expense?.date ?? .distantFuture) }
        lastKm = before.last?.km
    }

    /// Девять частых категорий и «Все»: помещаются над клавиатурой
    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 5), spacing: 10) {
            ForEach(frequent) { c in
                Button {
                    categoryByHand = true
                    withAnimation(.snappy) { category = c }
                } label: {
                    SelectableTile(selected: c == category, label: c.title) {
                        SymbolTile(symbol: c.symbol, color: c.color, size: 44)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(c == category ? .isSelected : [])
            }
            Button {
                hideKeyboard()
                showAll = true
            } label: {
                SelectableTile(selected: false, label: "Все") {
                    SymbolTile(symbol: "ellipsis", color: .white, size: 44)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Все категории")
        }
        .padding(.vertical, 4)
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
    }

    /// Плитки не меняются местами: редкая категория встаёт на последнее место
    private func select(_ c: ExpenseCategory) {
        category = c
        if !frequent.contains(c), !frequent.isEmpty { frequent[frequent.count - 1] = c }
    }

    /// Чем чаще категория встречалась за последние три месяца, тем раньше она в наборе
    private func loadFrequent() -> [ExpenseCategory] {
        let start = Date.now.addingMonths(-3)
        let recent = (try? ctx.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.date >= start },
                                                              sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        return IconGuess.frequent(recent.map(\.category),
                                  fallback: [.groceries, .cafe, .transport, .taxi, .marketplace, .pharmacy,
                                             .clothes, .home, .fun],
                                  must: category, count: 9)
    }

    private func save() {
        guard let value = parseAmount(amount) else { return }
        let text = note.trimmingCharacters(in: .whitespaces)
        let odometer = category == .fuel ? parseAmount(km) : nil
        let mileageChanged = odometer != expense?.odometer
        if let e = expense {
            e.amount = value
            e.categoryRaw = category.rawValue
            e.date = date
            e.note = text
            e.odometer = odometer
        } else {
            let e = Expense(amount: value, date: date, category: category, note: text)
            e.odometer = odometer
            ctx.insert(e)
        }
        // От пробега зависят сроки обслуживания
        if mileageChanged {
            try? ctx.save()
            Reminders.refresh(ctx)
        }
        dismiss()
    }
}

/// Все категории расходов. Нажал — выбрал, окно закрылось
private struct ExpenseCategoryPicker: View {
    @Environment(\.dismiss) private var dismiss
    let selected: ExpenseCategory
    let onPick: (ExpenseCategory) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                PickerGrid(items: ExpenseCategory.allCases,
                           isSelected: { $0 == selected },
                           label: { $0.title },
                           tile: { SymbolTile(symbol: $0.symbol, color: $0.color, size: 44) },
                           onPick: { c in
                               onPick(c)
                               dismiss()
                           })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("Категория")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
