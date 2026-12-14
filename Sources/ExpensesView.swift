import SwiftUI
import SwiftData

struct ExpensesView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Expense.date, order: .reverse) private var all: [Expense]
    @State private var month = Date.now.startOfMonth
    @State private var showAdd = false
    @State private var editing: Expense?

    private var items: [Expense] {
        all.filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
    }
    private var total: Double { items.reduce(0) { $0 + $1.amount } }
    private struct Part: Identifiable {
        let category: ExpenseCategory
        let sum: Double
        var id: String { category.rawValue }
    }
    private struct Day: Identifiable {
        let day: Date
        let list: [Expense]
        var id: Date { day }
    }
    private var parts: [Part] {
        Dictionary(grouping: items, by: { $0.category })
            .map { Part(category: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.sum > $1.sum }
    }
    private var days: [Day] {
        Dictionary(grouping: items, by: { Calendar.current.startOfDay(for: $0.date) })
            .sorted { $0.key > $1.key }
            .map { Day(day: $0.key, list: $0.value) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section { summary }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                if items.isEmpty {
                    Section {
                        ContentUnavailableView("Трат пока нет",
                                               systemImage: "chart.bar",
                                               description: Text("Нажми +, чтобы записать расход"))
                    }
                    .listRowBackground(Color.clear)
                }

                ForEach(days) { group in
                    Section(group.day.dayHeader) {
                        ForEach(group.list) { e in
                            Button { editing = e } label: { ExpenseRow(expense: e) }
                                .buttonStyle(.plain)
                                .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                                .swipeActions {
                                    Button(role: .destructive) {
                                        withAnimation { ctx.delete(e) }
                                    } label: { Label("Удалить", systemImage: "trash") }
                                }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Расходы")
            .toolbar {
                MonthToolbar(month: $month)
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Добавить расход")
                }
            }
            .sheet(isPresented: $showAdd) { ExpenseEditor(expense: nil) }
            .sheet(item: $editing) { ExpenseEditor(expense: $0) }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(month.monthTitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Потрачено за месяц")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(total.rub)
                    .font(.system(size: 38, weight: .bold))
                    .monospacedDigit()
            }
            if total > 0 {
                GeometryReader { geo in
                    let gaps = CGFloat(max(parts.count - 1, 0)) * 2
                    HStack(spacing: 2) {
                        ForEach(parts) { part in
                            Rectangle()
                                .fill(part.category.color)
                                .frame(width: max(2, (geo.size.width - gaps) * part.sum / total))
                        }
                    }
                }
                .frame(height: 10)
                .clipShape(Capsule())

                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                    ForEach(parts) { part in
                        HStack(spacing: 6) {
                            Circle().fill(part.category.color).frame(width: 8, height: 8)
                            Text("\(part.category.title) · \(part.sum.rub)")
                                .font(.footnote)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

struct ExpenseRow: View {
    let expense: Expense

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: expense.category.symbol, color: expense.category.color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(expense.category.title).font(.body.weight(.medium))
                if !expense.note.isEmpty {
                    Text(expense.note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text("−" + expense.amount.rub)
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

    init(expense: Expense?) {
        self.expense = expense
        _amount = State(initialValue: expense.map { amountText($0.amount) } ?? "")
        _category = State(initialValue: expense?.category ?? .groceries)
        _date = State(initialValue: expense?.date ?? .now)
        _note = State(initialValue: expense?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        TextField("0", text: $amount)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 34, weight: .bold))
                        Text("₽").font(.title).foregroundStyle(.secondary)
                    }
                    TextField("Комментарий (необязательно)", text: $note)
                }

                Section("Категория") {
                    PickerGrid(items: ExpenseCategory.allCases,
                               isSelected: { $0 == category },
                               label: { $0.title },
                               tile: { SymbolTile(symbol: $0.symbol, color: $0.color, size: 46) },
                               onPick: { category = $0 })
                }

                Section {
                    DatePicker("Дата", selection: $date, displayedComponents: [.date, .hourAndMinute])
                }

                if let expense {
                    Section {
                        Button("Удалить расход", role: .destructive) {
                            ctx.delete(expense)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(expense == nil ? "Новый расход" : "Расход")
            .navigationBarTitleDisplayMode(.inline)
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

    private func save() {
        guard let value = parseAmount(amount) else { return }
        let text = note.trimmingCharacters(in: .whitespaces)
        if let e = expense {
            e.amount = value
            e.categoryRaw = category.rawValue
            e.date = date
            e.note = text
        } else {
            ctx.insert(Expense(amount: value, date: date, category: category, note: text))
        }
        dismiss()
    }
}
