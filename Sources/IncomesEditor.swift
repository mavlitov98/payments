import SwiftUI
import SwiftData

/// Доходы: аванс, зарплата и т.п. Список и итог за месяц; нажал на доход — форма
struct IncomesEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Income.day), SortDescriptor(\Income.createdAt)]) private var incomes: [Income]
    /// true — экран внутри «Настроек» (без своей навигации и кнопки «Закрыть»)
    var embedded = false

    @State private var adding = false
    @State private var editing: Income?

    private var regular: [Income] { incomes.regular }
    private var once: [Income] { incomes.once }
    private var total: Double { regular.reduce(0) { $0 + $1.amount } }

    var body: some View {
        if embedded {
            list
        } else {
            NavigationStack {
                list.toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Закрыть")
                    }
                }
            }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summary
                if !regular.isEmpty {
                    rows(regular)
                        .padding(.vertical, 4)
                        .card(26)
                }
                if !once.isEmpty {
                    GlassSection(title: "Разовые") { rows(once) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .animation(.snappy, value: incomes.map(\.id))
        }
        .background(AppBackground())
        .navigationTitle("Доходы")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Новый доход")
            }
        }
        .sheet(isPresented: $adding) { IncomeEditor(income: nil, suggestedDay: regular.isEmpty ? 10 : 25) }
        .sheet(item: $editing) { IncomeEditor(income: $0) }
    }

    /// Итог сверху: сколько в месяц
    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("В месяц")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(total.rub)
                .font(.system(size: 38, weight: .heavy))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: total)
            if regular.isEmpty {
                Text("Добавь аванс и зарплату — покажу, какие платежи оплачивать из какого дохода")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    private func rows(_ list: [Income]) -> some View {
        VStack(spacing: 0) {
            ForEach(list) { income in
                Button { editing = income } label: { row(income) }
                    .buttonStyle(.plain)
                if income.id != list.last?.id { RowDivider() }
            }
        }
    }

    private func row(_ income: Income) -> some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: "banknote.fill", color: Tint.green, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(income.name.isEmpty ? "Доход" : income.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(income.onceDate?.dayMonthSmart ?? "\(income.day)-го числа")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(income.amount.rub)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

/// Доход: сумма, название и число месяца либо дата, если он разовый
struct IncomeEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx

    let income: Income?
    @State private var amount: String
    @State private var name: String
    @State private var day: Int
    @State private var isOnce: Bool
    @State private var date: Date
    @State private var confirmDelete = false

    init(income: Income?, suggestedDay: Int = 25) {
        self.income = income
        _amount = State(initialValue: income.flatMap { $0.amount > 0 ? amountText($0.amount) : nil } ?? "")
        _name = State(initialValue: income?.name ?? "")
        _day = State(initialValue: income?.day ?? suggestedDay)
        _isOnce = State(initialValue: income?.isOnce ?? false)
        _date = State(initialValue: income?.onceDate ?? .now)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmed.isEmpty && parseAmount(amount) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $name)
                        .font(.body.weight(.medium))
                        .frame(minHeight: 38)
                } header: {
                    AmountField(text: $amount, color: tookColor, autofocus: income == nil).amountHeader()
                }
                .glassRows()

                Section {
                    MenuRow(title: "Повтор", selection: $isOnce.animation(.snappy),
                            options: [(value: false, title: "Каждый месяц"), (value: true, title: "Один раз")])
                    if isOnce {
                        DateRow(title: "Дата", date: $date)
                    } else {
                        DayOfMonthRow(title: "Число месяца", day: $day)
                    }
                }
                .glassRows()

                if let income {
                    Section {
                        Button("Удалить доход", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить «\(income.name)»?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Удалить", role: .destructive) {
                                    ctx.delete(income)
                                    try? ctx.save()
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
            .navigationTitle(income == nil ? "Новый доход" : "Доход")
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

    private func save() {
        guard let value = parseAmount(amount) else { return }
        if let income {
            income.name = trimmed
            income.amount = value
            income.day = day
            income.onceDate = isOnce ? date.noon : nil
        } else {
            ctx.insert(Income(name: trimmed, day: day, amount: value, onceDate: isOnce ? date.noon : nil))
        }
        try? ctx.save()
        dismiss()
    }
}
